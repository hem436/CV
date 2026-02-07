#include <esp_system.h>
#include <nvs_flash.h>
#include <inttypes.h>
#include <string.h>
#include <sys/stat.h>
#include <dirent.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/gpio.h"
#include "esp_vfs_fat.h"
#include "sdmmc_cmd.h"
#include "driver/sdmmc_host.h"

#define CONFIG_BOARD_ESP32CAM_AITHINKER 1
#include "esp_camera.h"
#include "esp_http_server.h"
#include "esp_timer.h"
#include "camera_pins.h"
#include "connect_wifi.h"

static const char *TAG = "esp32-cam Webserver";

// SD Card mount point
#define MOUNT_POINT "/sdcard"

// Recording state
static volatile bool is_recording = false;
static TaskHandle_t recording_task_handle = NULL;
static char current_filename[64] = {0};

#define PART_BOUNDARY "123456789000000000000987654321"
static const char* _STREAM_CONTENT_TYPE = "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char* _STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char* _STREAM_PART = "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

#define CONFIG_XCLK_FREQ 20000000

// SD Card initialization
static esp_err_t init_sd_card(void)
{
    esp_err_t ret;

    esp_vfs_fat_sdmmc_mount_config_t mount_config = {
        .format_if_mount_failed = false,
        .max_files = 5,
        .allocation_unit_size = 16 * 1024
    };

    sdmmc_card_t *card;
    const char mount_point[] = MOUNT_POINT;

    ESP_LOGI(TAG, "Initializing SD card using SDMMC peripheral");

    sdmmc_host_t host = SDMMC_HOST_DEFAULT();
    host.max_freq_khz = SDMMC_FREQ_HIGHSPEED;  // Use high speed mode

    // For ESP32-CAM, use 1-bit mode to avoid conflicts with flash
    sdmmc_slot_config_t slot_config = SDMMC_SLOT_CONFIG_DEFAULT();
    slot_config.width = 1;  // 1-bit mode

    // ESP32-CAM SD card pins (directly accessible to slot)
    slot_config.clk = GPIO_NUM_14;
    slot_config.cmd = GPIO_NUM_15;
    slot_config.d0 = GPIO_NUM_2;
    slot_config.d1 = GPIO_NUM_NC;
    slot_config.d2 = GPIO_NUM_NC;
    slot_config.d3 = GPIO_NUM_NC;

    gpio_set_pull_mode(GPIO_NUM_15, GPIO_PULLUP_ONLY);  // CMD
    gpio_set_pull_mode(GPIO_NUM_2, GPIO_PULLUP_ONLY);   // D0

    ret = esp_vfs_fat_sdmmc_mount(mount_point, &host, &slot_config, &mount_config, &card);

    if (ret != ESP_OK) {
        if (ret == ESP_FAIL) {
            ESP_LOGE(TAG, "Failed to mount filesystem");
        } else {
            ESP_LOGE(TAG, "Failed to initialize the card (%s)", esp_err_to_name(ret));
        }
        return ret;
    }

    ESP_LOGI(TAG, "SD card mounted successfully");
    sdmmc_card_print_info(stdout, card);

    return ESP_OK;
}

static esp_err_t init_camera(void)
{
    camera_config_t camera_config = {
        .pin_pwdn  = CAM_PIN_PWDN,
        .pin_reset = CAM_PIN_RESET,
        .pin_xclk = CAM_PIN_XCLK,
        .pin_sccb_sda = CAM_PIN_SIOD,
        .pin_sccb_scl = CAM_PIN_SIOC,

        .pin_d7 = CAM_PIN_D7,
        .pin_d6 = CAM_PIN_D6,
        .pin_d5 = CAM_PIN_D5,
        .pin_d4 = CAM_PIN_D4,
        .pin_d3 = CAM_PIN_D3,
        .pin_d2 = CAM_PIN_D2,
        .pin_d1 = CAM_PIN_D1,
        .pin_d0 = CAM_PIN_D0,
        .pin_vsync = CAM_PIN_VSYNC,
        .pin_href = CAM_PIN_HREF,
        .pin_pclk = CAM_PIN_PCLK,

        .xclk_freq_hz = CONFIG_XCLK_FREQ,
        .ledc_timer = LEDC_TIMER_0,
        .ledc_channel = LEDC_CHANNEL_0,

        .pixel_format = PIXFORMAT_JPEG,
        .frame_size = FRAMESIZE_QXGA,

        .jpeg_quality = 12,
        .fb_count = 2,
        .grab_mode = CAMERA_GRAB_LATEST,
        .fb_location = CAMERA_FB_IN_PSRAM,
    };
    
    esp_err_t err = esp_camera_init(&camera_config);
    if (err != ESP_OK)
    {
        ESP_LOGE(TAG, "Camera init failed with error 0x%x", err);
        return err;
    }
    
    sensor_t * s = esp_camera_sensor_get();
    if (s) {
        s->set_brightness(s, 0);
        s->set_contrast(s, 0);
        s->set_saturation(s, 0);
        s->set_whitebal(s, 1);
        s->set_awb_gain(s, 1);
        s->set_wb_mode(s, 0);
        s->set_exposure_ctrl(s, 1);
        s->set_aec2(s, 0);
        s->set_gain_ctrl(s, 1);
        s->set_agc_gain(s, 0);
        s->set_gainceiling(s, (gainceiling_t)0);
        s->set_bpc(s, 0);
        s->set_wpc(s, 1);
        s->set_raw_gma(s, 1);
        s->set_lenc(s, 1);
        s->set_dcw(s, 1);
    }
    
    return ESP_OK;
}

// Recording task - saves MJPEG frames to SD card
static void recording_task(void *arg)
{
    FILE *fp = NULL;
    camera_fb_t *fb = NULL;
    uint32_t frame_count = 0;
    int64_t start_time = esp_timer_get_time();
    
    // Target frame rate
    const int target_fps = 15;
    const int frame_delay_ms = 1000 / target_fps;

    // Create filename with timestamp
    snprintf(current_filename, sizeof(current_filename), 
             MOUNT_POINT "/video_%lld.avi", start_time / 1000000);

    fp = fopen(current_filename, "wb");
    if (!fp) {
        ESP_LOGE(TAG, "Failed to open file for recording: %s", current_filename);
        is_recording = false;
        vTaskDelete(NULL);
        return;
    }

    // Write AVI header placeholder (will update later)
    // AVI header structure for MJPEG
    uint8_t avi_header[512] = {0};
    fwrite(avi_header, 1, sizeof(avi_header), fp);
    
    // MOVI list start
    const char movi_header[] = {'L', 'I', 'S', 'T', 0, 0, 0, 0, 'm', 'o', 'v', 'i'};
    long movi_start = ftell(fp);
    fwrite(movi_header, 1, sizeof(movi_header), fp);

    ESP_LOGI(TAG, "Recording started: %s", current_filename);

    uint32_t total_size = 0;
    int64_t last_frame_time = esp_timer_get_time();

    while (is_recording) {
        fb = esp_camera_fb_get();
        if (!fb) {
            ESP_LOGE(TAG, "Camera capture failed during recording");
            vTaskDelay(pdMS_TO_TICKS(10));
            continue;
        }

        // Write frame chunk header: "00dc" + size (little endian)
        uint8_t chunk_header[8] = {'0', '0', 'd', 'c', 0, 0, 0, 0};
        chunk_header[4] = (fb->len) & 0xFF;
        chunk_header[5] = (fb->len >> 8) & 0xFF;
        chunk_header[6] = (fb->len >> 16) & 0xFF;
        chunk_header[7] = (fb->len >> 24) & 0xFF;
        
        fwrite(chunk_header, 1, 8, fp);

        // Write JPEG frame
        size_t written = fwrite(fb->buf, 1, fb->len, fp);
        if (written != fb->len) {
            ESP_LOGE(TAG, "Failed to write frame to SD card");
            esp_camera_fb_return(fb);
            break;
        }

        // Pad to word boundary if needed
        if (fb->len % 2 != 0) {
            uint8_t pad = 0;
            fwrite(&pad, 1, 1, fp);
            total_size += 1;
        }

        total_size += 8 + fb->len;
        frame_count++;
        esp_camera_fb_return(fb);

        // Maintain consistent frame rate
        int64_t now = esp_timer_get_time();
        int64_t elapsed_ms = (now - last_frame_time) / 1000;
        if (elapsed_ms < frame_delay_ms) {
            vTaskDelay(pdMS_TO_TICKS(frame_delay_ms - elapsed_ms));
        }
        last_frame_time = esp_timer_get_time();
    }

    // Update MOVI list size
    long movi_end = ftell(fp);
    uint32_t movi_size = movi_end - movi_start - 8;
    fseek(fp, movi_start + 4, SEEK_SET);
    fwrite(&movi_size, 4, 1, fp);

    // Now write proper AVI header
    fseek(fp, 0, SEEK_SET);
    
    // Get first frame for dimensions (assume VGA 640x480)
    uint32_t width = 640;
    uint32_t height = 480;
    uint32_t fps = target_fps;
    uint32_t total_frames = frame_count;
    uint32_t file_size = movi_end - 8;
    
    // Build AVI header
    uint8_t header[512];
    int pos = 0;
    
    // RIFF header
    memcpy(&header[pos], "RIFF", 4); pos += 4;
    memcpy(&header[pos], &file_size, 4); pos += 4;
    memcpy(&header[pos], "AVI ", 4); pos += 4;
    
    // hdrl LIST
    memcpy(&header[pos], "LIST", 4); pos += 4;
    uint32_t hdrl_size = 192;
    memcpy(&header[pos], &hdrl_size, 4); pos += 4;
    memcpy(&header[pos], "hdrl", 4); pos += 4;
    
    // avih chunk (main AVI header)
    memcpy(&header[pos], "avih", 4); pos += 4;
    uint32_t avih_size = 56;
    memcpy(&header[pos], &avih_size, 4); pos += 4;
    
    uint32_t microsec_per_frame = 1000000 / fps;
    memcpy(&header[pos], &microsec_per_frame, 4); pos += 4;  // dwMicroSecPerFrame
    uint32_t max_bytes_per_sec = width * height * 3 * fps;
    memcpy(&header[pos], &max_bytes_per_sec, 4); pos += 4;   // dwMaxBytesPerSec
    uint32_t padding_granularity = 0;
    memcpy(&header[pos], &padding_granularity, 4); pos += 4; // dwPaddingGranularity
    uint32_t flags = 0x10;  // AVIF_HASINDEX
    memcpy(&header[pos], &flags, 4); pos += 4;               // dwFlags
    memcpy(&header[pos], &total_frames, 4); pos += 4;        // dwTotalFrames
    uint32_t initial_frames = 0;
    memcpy(&header[pos], &initial_frames, 4); pos += 4;      // dwInitialFrames
    uint32_t streams = 1;
    memcpy(&header[pos], &streams, 4); pos += 4;             // dwStreams
    uint32_t suggested_buffer = width * height * 3;
    memcpy(&header[pos], &suggested_buffer, 4); pos += 4;    // dwSuggestedBufferSize
    memcpy(&header[pos], &width, 4); pos += 4;               // dwWidth
    memcpy(&header[pos], &height, 4); pos += 4;              // dwHeight
    uint32_t reserved[4] = {0, 0, 0, 0};
    memcpy(&header[pos], reserved, 16); pos += 16;           // dwReserved[4]
    
    // strl LIST (stream list)
    memcpy(&header[pos], "LIST", 4); pos += 4;
    uint32_t strl_size = 116;
    memcpy(&header[pos], &strl_size, 4); pos += 4;
    memcpy(&header[pos], "strl", 4); pos += 4;
    
    // strh chunk (stream header)
    memcpy(&header[pos], "strh", 4); pos += 4;
    uint32_t strh_size = 56;
    memcpy(&header[pos], &strh_size, 4); pos += 4;
    memcpy(&header[pos], "vids", 4); pos += 4;               // fccType
    memcpy(&header[pos], "MJPG", 4); pos += 4;               // fccHandler
    uint32_t strh_flags = 0;
    memcpy(&header[pos], &strh_flags, 4); pos += 4;          // dwFlags
    uint16_t priority = 0, language = 0;
    memcpy(&header[pos], &priority, 2); pos += 2;            // wPriority
    memcpy(&header[pos], &language, 2); pos += 2;            // wLanguage
    memcpy(&header[pos], &initial_frames, 4); pos += 4;      // dwInitialFrames
    uint32_t scale = 1;
    memcpy(&header[pos], &scale, 4); pos += 4;               // dwScale
    memcpy(&header[pos], &fps, 4); pos += 4;                 // dwRate
    uint32_t start = 0;
    memcpy(&header[pos], &start, 4); pos += 4;               // dwStart
    memcpy(&header[pos], &total_frames, 4); pos += 4;        // dwLength
    memcpy(&header[pos], &suggested_buffer, 4); pos += 4;    // dwSuggestedBufferSize
    uint32_t quality = 10000;
    memcpy(&header[pos], &quality, 4); pos += 4;             // dwQuality
    uint32_t sample_size = 0;
    memcpy(&header[pos], &sample_size, 4); pos += 4;         // dwSampleSize
    uint16_t frame_rect[4] = {0, 0, (uint16_t)width, (uint16_t)height};
    memcpy(&header[pos], frame_rect, 8); pos += 8;           // rcFrame
    
    // strf chunk (stream format - BITMAPINFOHEADER)
    memcpy(&header[pos], "strf", 4); pos += 4;
    uint32_t strf_size = 40;
    memcpy(&header[pos], &strf_size, 4); pos += 4;
    uint32_t bi_size = 40;
    memcpy(&header[pos], &bi_size, 4); pos += 4;             // biSize
    memcpy(&header[pos], &width, 4); pos += 4;               // biWidth
    memcpy(&header[pos], &height, 4); pos += 4;              // biHeight
    uint16_t planes = 1;
    memcpy(&header[pos], &planes, 2); pos += 2;              // biPlanes
    uint16_t bit_count = 24;
    memcpy(&header[pos], &bit_count, 2); pos += 2;           // biBitCount
    memcpy(&header[pos], "MJPG", 4); pos += 4;               // biCompression
    uint32_t image_size = width * height * 3;
    memcpy(&header[pos], &image_size, 4); pos += 4;          // biSizeImage
    uint32_t x_pels = 0, y_pels = 0;
    memcpy(&header[pos], &x_pels, 4); pos += 4;              // biXPelsPerMeter
    memcpy(&header[pos], &y_pels, 4); pos += 4;              // biYPelsPerMeter
    uint32_t clr_used = 0, clr_important = 0;
    memcpy(&header[pos], &clr_used, 4); pos += 4;            // biClrUsed
    memcpy(&header[pos], &clr_important, 4); pos += 4;       // biClrImportant
    
    // Pad to 512 bytes (movi_start)
    while (pos < 512) {
        header[pos++] = 0;
    }
    
    fwrite(header, 1, 512, fp);
    fclose(fp);

    int64_t duration = (esp_timer_get_time() - start_time) / 1000000;
    ESP_LOGI(TAG, "Recording stopped: %" PRIu32 " frames in %" PRId64 " seconds @ %d fps", 
             frame_count, duration, target_fps);

    recording_task_handle = NULL;
    vTaskDelete(NULL);
}

// Handler to start recording
static esp_err_t start_record_handler(httpd_req_t *req)
{
    if (is_recording) {
        httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "Already recording");
        return ESP_FAIL;
    }

    is_recording = true;
    xTaskCreatePinnedToCore(recording_task, "recording_task", 4096, NULL, 5, 
                            &recording_task_handle, 1);

    const char *resp = "{\"status\":\"recording started\"}";
    httpd_resp_set_type(req, "application/json");
    httpd_resp_send(req, resp, strlen(resp));
    return ESP_OK;
}

// Handler to stop recording
static esp_err_t stop_record_handler(httpd_req_t *req)
{
    if (!is_recording) {
        httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "Not recording");
        return ESP_FAIL;
    }

    is_recording = false;

    // Wait for task to finish
    vTaskDelay(pdMS_TO_TICKS(500));

    char resp[128];
    snprintf(resp, sizeof(resp), "{\"status\":\"recording stopped\",\"file\":\"%s\"}", 
             current_filename);
    httpd_resp_set_type(req, "application/json");
    httpd_resp_send(req, resp, strlen(resp));
    return ESP_OK;
}

// Handler to get recording status
static esp_err_t status_handler(httpd_req_t *req)
{
    char resp[128];
    snprintf(resp, sizeof(resp), 
             "{\"recording\":%s,\"file\":\"%s\"}", 
             is_recording ? "true" : "false",
             is_recording ? current_filename : "");
    httpd_resp_set_type(req, "application/json");
    httpd_resp_send(req, resp, strlen(resp));
    return ESP_OK;
}

// Handler to list recorded files
static esp_err_t list_files_handler(httpd_req_t *req)
{
    DIR *dir = opendir(MOUNT_POINT);
    if (!dir) {
        httpd_resp_send_err(req, HTTPD_500_INTERNAL_SERVER_ERROR, "Failed to open directory");
        return ESP_FAIL;
    }

    httpd_resp_set_type(req, "application/json");
    httpd_resp_sendstr_chunk(req, "{\"files\":[");

    struct dirent *entry;
    bool first = true;
    char filepath[300];
    char buf[350];

    while ((entry = readdir(dir)) != NULL) {
        // Match both .mjpeg and .avi files
        if (strstr(entry->d_name, ".mjpeg") != NULL || strstr(entry->d_name, ".avi") != NULL) {
            snprintf(filepath, sizeof(filepath), MOUNT_POINT "/%s", entry->d_name);
            
            struct stat st;
            if (stat(filepath, &st) != 0) {
                continue;
            }

            snprintf(buf, sizeof(buf), "%s{\"name\":\"%.255s\",\"size\":%ld}",
                     first ? "" : ",", entry->d_name, st.st_size);
            httpd_resp_sendstr_chunk(req, buf);
            first = false;
        }
    }

    closedir(dir);
    httpd_resp_sendstr_chunk(req, "]}");
    httpd_resp_sendstr_chunk(req, NULL);
    return ESP_OK;
}


// Handler for live stream
esp_err_t jpg_stream_httpd_handler(httpd_req_t *req)
{
    camera_fb_t *fb = NULL;
    esp_err_t res = ESP_OK;
    size_t _jpg_buf_len;
    uint8_t *_jpg_buf;
    char part_buf[64];
    static int64_t last_frame = 0;
    
    if (!last_frame) {
        last_frame = esp_timer_get_time();
    }

    res = httpd_resp_set_type(req, _STREAM_CONTENT_TYPE);
    if (res != ESP_OK) {
        return res;
    }

    while (true) {
        fb = esp_camera_fb_get();
        if (!fb) {
            ESP_LOGE(TAG, "Camera capture failed");
            res = ESP_FAIL;
            break;
        }

        if (fb->format != PIXFORMAT_JPEG) {
            bool jpeg_converted = frame2jpg(fb, 80, &_jpg_buf, &_jpg_buf_len);
            if (!jpeg_converted) {
                ESP_LOGE(TAG, "JPEG compression failed");
                esp_camera_fb_return(fb);
                res = ESP_FAIL;
                continue;
            }
        } else {
            _jpg_buf_len = fb->len;
            _jpg_buf = fb->buf;
        }

        if (res == ESP_OK) {
            res = httpd_resp_send_chunk(req, _STREAM_BOUNDARY, strlen(_STREAM_BOUNDARY));
        }
        if (res == ESP_OK) {
            size_t hlen = snprintf(part_buf, sizeof(part_buf), _STREAM_PART, _jpg_buf_len);
            res = httpd_resp_send_chunk(req, part_buf, hlen);
        }
        if (res == ESP_OK) {
            res = httpd_resp_send_chunk(req, (const char *)_jpg_buf, _jpg_buf_len);
        }

        if (fb->format != PIXFORMAT_JPEG) {
            free(_jpg_buf);
        }
        esp_camera_fb_return(fb);

        if (res != ESP_OK) {
            break;
        }

        int64_t fr_end = esp_timer_get_time();
        int64_t frame_time = fr_end - last_frame;
        last_frame = fr_end;
        frame_time /= 1000;

        ESP_LOGI(TAG, "MJPG: %" PRIu32 "KB %" PRIu32 "ms (%.1ffps)",
                 (uint32_t)(_jpg_buf_len / 1024),
                 (uint32_t)frame_time, 
                 1000.0 / (uint32_t)frame_time);
    }

    last_frame = 0;
    return res;
}

// URI handlers
static const httpd_uri_t uri_stream = {
    .uri = "/",
    .method = HTTP_GET,
    .handler = jpg_stream_httpd_handler,
    .user_ctx = NULL
};

static const httpd_uri_t uri_start_record = {
    .uri = "/record/start",
    .method = HTTP_GET,
    .handler = start_record_handler,
    .user_ctx = NULL
};

static const httpd_uri_t uri_stop_record = {
    .uri = "/record/stop",
    .method = HTTP_GET,
    .handler = stop_record_handler,
    .user_ctx = NULL
};

static const httpd_uri_t uri_status = {
    .uri = "/status",
    .method = HTTP_GET,
    .handler = status_handler,
    .user_ctx = NULL
};

static const httpd_uri_t uri_list_files = {
    .uri = "/files",
    .method = HTTP_GET,
    .handler = list_files_handler,
    .user_ctx = NULL
};

httpd_handle_t setup_server(void)
{
    httpd_config_t config = HTTPD_DEFAULT_CONFIG();
    config.max_uri_handlers = 8;
    httpd_handle_t stream_httpd = NULL;

    if (httpd_start(&stream_httpd, &config) == ESP_OK) {
        httpd_register_uri_handler(stream_httpd, &uri_stream);
        httpd_register_uri_handler(stream_httpd, &uri_start_record);
        httpd_register_uri_handler(stream_httpd, &uri_stop_record);
        httpd_register_uri_handler(stream_httpd, &uri_status);
        httpd_register_uri_handler(stream_httpd, &uri_list_files);
        ESP_LOGI(TAG, "HTTP server started with recording endpoints");
    }

    return stream_httpd;
}

void app_main(void)
{
    esp_err_t err;

    // Initialize NVS
    esp_err_t ret = nvs_flash_init();
    if (ret == ESP_ERR_NVS_NO_FREE_PAGES || ret == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        ESP_ERROR_CHECK(nvs_flash_erase());
        ret = nvs_flash_init();
    }

    // Initialize SD card first
    err = init_sd_card();
    if (err != ESP_OK) {
        ESP_LOGW(TAG, "SD card init failed, recording will not be available");
    }

    connect_wifi();

    if (wifi_connect_status) {
        err = init_camera();
        if (err != ESP_OK) {
            ESP_LOGE(TAG, "Camera init error: %s", esp_err_to_name(err));
            return;
        }
        setup_server();
        ESP_LOGI(TAG, "ESP32 CAM Web Server is up and running");
        ESP_LOGI(TAG, "Endpoints:");
        ESP_LOGI(TAG, "  /              - Live stream");
        ESP_LOGI(TAG, "  /record/start  - Start recording to SD");
        ESP_LOGI(TAG, "  /record/stop   - Stop recording");
        ESP_LOGI(TAG, "  /status        - Get recording status");
        ESP_LOGI(TAG, "  /files         - List recorded files");
    } else {
        ESP_LOGE(TAG, "Failed to connect to Wi-Fi, check your network credentials");
    }
}
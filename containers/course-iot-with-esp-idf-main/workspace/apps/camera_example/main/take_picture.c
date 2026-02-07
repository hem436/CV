/**
 * This example takes a picture every 5s and print its size on serial monitor.
 */

// =============================== SETUP ======================================

// 1. Board setup (Uncomment):
// #define BOARD_WROVER_KIT
// #define BOARD_ESP32CAM_AITHINKER
// #define BOARD_ESP32S3_WROOM
// #define BOARD_ESP32S3_XIAO
// #define BOARD_ESP32S3_GOOUUU
// #define BOARD_ESP32S3_XIAO

/**
 * 2. Kconfig setup
 *
 * If you have a Kconfig file, copy the content from
 *  https://github.com/espressif/esp32-camera/blob/master/Kconfig into it.
 * In case you haven't, copy and paste this Kconfig file inside the src directory.
 * This Kconfig file has definitions that allows more control over the camera and
 * how it will be initialized.
 */

/**
 * 3. Enable PSRAM on sdkconfig:
 *
 * CONFIG_ESP32_SPIRAM_SUPPORT=y
 *
 * More info on
 * https://docs.espressif.com/projects/esp-idf/en/latest/esp32/api-reference/kconfig.html#config-esp32-spiram-support
 */

// ================================ CODE ======================================

#include <esp_log.h>
#include <esp_system.h>
#include <nvs_flash.h>
#include <sys/param.h>
#include <string.h>
#include <stdio.h>
#include <sys/stat.h>
#include <dirent.h>
#include <errno.h>
#include <unistd.h>
#include <time.h>
#include <sys/time.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

// SD Card includes
#include "esp_vfs_fat.h"
#include "sdmmc_cmd.h"
#include "driver/sdmmc_host.h"

// support IDF 5.x
#ifndef portTICK_RATE_MS
#define portTICK_RATE_MS portTICK_PERIOD_MS
#endif

#include "esp_camera.h"

// #define BOARD_WROVER_KIT 1
#define BOARD_ESP32CAM_AITHINKER 1

#include "camera_pinout.h"

static const char *TAG = "example:take_picture";

// SD Card mount point
#define MOUNT_POINT "/sdcard"

// Image counter for unique filenames
static int image_counter = 0;

#if ESP_CAMERA_SUPPORTED

/**
 * @brief Initialize the SD card using SDMMC interface (1-bit mode for ESP32-CAM)
 * 
 * ESP32-CAM AI Thinker SD Card pins:
 * - CLK:  GPIO 14
 * - CMD:  GPIO 15
 * - DATA0: GPIO 2
 * 
 * @return ESP_OK on success, error code otherwise
 */
static esp_err_t init_sd_card(void)
{
    esp_err_t ret;

    ESP_LOGI(TAG, "Initializing SD card");

    // Options for mounting the filesystem
    esp_vfs_fat_sdmmc_mount_config_t mount_config = {
        .format_if_mount_failed = false,
        .max_files = 5,
        .allocation_unit_size = 16 * 1024
    };

    sdmmc_card_t *card;

    ESP_LOGI(TAG, "Using SDMMC peripheral");

    // Configure SDMMC host for 1-bit mode (safer for ESP32-CAM)
    sdmmc_host_t host = SDMMC_HOST_DEFAULT();
    host.flags = SDMMC_HOST_FLAG_1BIT;  // Use 1-bit mode to avoid conflicts with flash LED on GPIO 4

    // Configure slot (ESP32-CAM uses slot 1)
    sdmmc_slot_config_t slot_config = SDMMC_SLOT_CONFIG_DEFAULT();
    slot_config.width = 1;  // 1-bit mode

    // Enable internal pull-ups on CMD and DATA0 lines
    slot_config.flags |= SDMMC_SLOT_FLAG_INTERNAL_PULLUP;

    ESP_LOGI(TAG, "Mounting filesystem");
    ret = esp_vfs_fat_sdmmc_mount(MOUNT_POINT, &host, &slot_config, &mount_config, &card);

    if (ret != ESP_OK) {
        if (ret == ESP_FAIL) {
            ESP_LOGE(TAG, "Failed to mount filesystem. "
                     "If you want the card to be formatted, set format_if_mount_failed = true.");
        } else {
            ESP_LOGE(TAG, "Failed to initialize the card (%s). "
                     "Make sure SD card lines have pull-up resistors in place.", esp_err_to_name(ret));
        }
        return ret;
    }

    ESP_LOGI(TAG, "Filesystem mounted at %s", MOUNT_POINT);

    // Card has been initialized, print its properties
    sdmmc_card_print_info(stdout, card);

    // Test if we can write to the SD card
    FILE *test_file = fopen(MOUNT_POINT "/test.txt", "w");
    if (test_file == NULL) {
        ESP_LOGE(TAG, "SD card write test failed - cannot create test file");
        ESP_LOGE(TAG, "errno: %d", errno);
        return ESP_FAIL;
    }
    fprintf(test_file, "SD card test\n");
    fclose(test_file);
    
    // Remove test file
    unlink(MOUNT_POINT "/test.txt");
    ESP_LOGI(TAG, "SD card write test passed");

    return ESP_OK;
}

/**
 * @brief Get image filename with date and time
 * 
 * @param filepath Buffer to store the filepath
 * @param max_len Maximum length of the buffer
 */
static void get_next_image_filename(char *filepath, size_t max_len)
{
    time_t now;
    struct tm timeinfo;
    
    // Get current time
    time(&now);
    localtime_r(&now, &timeinfo);

    // Use date/time format: IMG_YYYYMMDD_HHMMSS.JPG
    snprintf(filepath, max_len, MOUNT_POINT "/IMG_%02d%02d%02d.JPG",
                timeinfo.tm_hour,
                timeinfo.tm_min,
                timeinfo.tm_sec);
    // Check if file exists, append counter if needed
    struct stat st;
    if (stat(filepath, &st) == 0) {
        image_counter++;
        snprintf(filepath, max_len, MOUNT_POINT "/IMG_%02d%02d%02d_%03d.JPG",
                timeinfo.tm_hour,
                timeinfo.tm_min,
                timeinfo.tm_sec,
                image_counter);
    }
}

/**
 * @brief Process and save the captured image to SD card
 * 
 * @param width Image width in pixels
 * @param height Image height in pixels
 * @param format Image pixel format
 * @param buf Pointer to image data buffer
 * @param len Length of image data in bytes
 * @return ESP_OK on success, error code otherwise
 */
static esp_err_t process_image(int width, int height, pixformat_t format, uint8_t *buf, size_t len)
{
    ESP_LOGI(TAG, "Processing image: %dx%d, format: %d, size: %zu bytes", width, height, format, len);

    // Generate unique filename
    char filepath[128];
    get_next_image_filename(filepath, sizeof(filepath));

    ESP_LOGI(TAG, "Saving image to: %s", filepath);

    // Open file for writing     
    FILE *file = fopen(filepath, "w");
    if (file == NULL) {
        ESP_LOGE(TAG, "Failed to open file for writing: %s (errno: %d)", filepath, errno);
        return ESP_FAIL;
    }

    // Write image data to file
    size_t written = fwrite(buf, 1, len, file);
    fflush(file);  // Ensure data is flushed to SD card
    
    if (written != len) {
        ESP_LOGE(TAG, "Failed to write complete image. Written: %zu, Expected: %zu", written, len);
        fclose(file);
        return ESP_FAIL;
    }

    // Close the file
    fclose(file);

    ESP_LOGI(TAG, "Image saved successfully: %s (%zu bytes)", filepath, len);

    return ESP_OK;
}


static camera_config_t camera_config = {
    .pin_pwdn = CAM_PIN_PWDN,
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

    //XCLK 20MHz or 10MHz for OV2640 double FPS (Experimental)
    .xclk_freq_hz = 20000000,
    .ledc_timer = LEDC_TIMER_0,
    .ledc_channel = LEDC_CHANNEL_0,

    .pixel_format = PIXFORMAT_JPEG, //YUV422,GRAYSCALE,RGB565,JPEG - Using JPEG for SD card storage
    .frame_size = FRAMESIZE_UXGA,    //QQVGA-UXGA, VGA (640x480) is a good balance for SD card storage

    .jpeg_quality = 10, //0-63, for OV series camera sensors, lower number means higher quality
    .fb_count = 1,       //When jpeg mode is used, if fb_count more than one, the driver will work in continuous mode.
    .fb_location = CAMERA_FB_IN_PSRAM,
    .grab_mode = CAMERA_GRAB_WHEN_EMPTY,
};

static esp_err_t init_camera(void)
{
    //initialize the camera
    esp_err_t err = esp_camera_init(&camera_config);
    if (err != ESP_OK)
    {
        ESP_LOGE(TAG, "Camera Init Failed");
        return err;
    }

    return ESP_OK;
}

static esp_err_t camera_capture(){
    //acquire a frame
    camera_fb_t * fb = esp_camera_fb_get();
    if (!fb) {
        ESP_LOGE(TAG, "Camera Capture Failed");
        return ESP_FAIL;
    }
    
    //save the image to SD card
    esp_err_t ret = process_image(fb->width, fb->height, fb->format, fb->buf, fb->len);
  
    //return the frame buffer back to the driver for reuse
    esp_camera_fb_return(fb);
    
    return ret;
}
#endif

void app_main(void)
{
#if ESP_CAMERA_SUPPORTED
    // Initialize SD card first
    if (ESP_OK != init_sd_card()) {
        ESP_LOGE(TAG, "SD card initialization failed");
        return;
    }

    // Initialize camera
    if (ESP_OK != init_camera()) {
        ESP_LOGE(TAG, "Camera initialization failed");
        return;
    }

    ESP_LOGI(TAG, "Camera and SD card initialized successfully");
    ESP_LOGI(TAG, "Starting image capture loop...");

    while (1)
    {
        ESP_LOGI(TAG, "Taking picture...");
        
        // Capture and save image to SD card
        esp_err_t ret = camera_capture();
        if (ret == ESP_OK) {
            ESP_LOGI(TAG, "Picture saved to SD card successfully");
        } else {
            ESP_LOGE(TAG, "Failed to save picture to SD card");
        }

        vTaskDelay(5000 / portTICK_RATE_MS);
    }
#else
    ESP_LOGE(TAG, "Camera support is not available for this chip");
    return;
#endif
}

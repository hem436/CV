function length = calculate_path_length(path)
%% Calculate total path length
% Inputs:
%   path - N x 2 array of path waypoints
% Output:
%   length - Total Euclidean path length

length = 0;
for i = 1:size(path, 1)-1
    length = length + norm(path(i+1, :) - path(i, :));
end

end

function smoothness = calculate_smoothness(path)
%% Calculate path smoothness
% Smoothness is measured by the average change in direction
% Lower values indicate smoother paths (less turning)
% 
% Inputs:
%   path - N x 2 array of path waypoints
% Output:
%   smoothness - Average turn angle in degrees

if size(path, 1) < 3
    smoothness = 0;
    return;
end

turn_angles = [];

for i = 2:size(path, 1)-1
    % Vector from point i-1 to i
    v1 = path(i, :) - path(i-1, :);
    % Vector from point i to i+1
    v2 = path(i+1, :) - path(i, :);
    
    % Normalize vectors
    v1_norm = norm(v1);
    v2_norm = norm(v2);
    
    if v1_norm > 0 && v2_norm > 0
        v1 = v1 / v1_norm;
        v2 = v2 / v2_norm;
        
        % Calculate angle using dot product
        cos_angle = max(-1, min(1, dot(v1, v2)));
        angle_rad = acos(cos_angle);
        angle_deg = rad2deg(angle_rad);
        
        turn_angles = [turn_angles, angle_deg];
    end
end

if isempty(turn_angles)
    smoothness = 0;
else
    smoothness = mean(turn_angles);
end

end

function visualize_path(map, path, title_str)
%% Visualize path on map
% Inputs:
%   map - Occupancy grid
%   path - N x 2 path waypoints
%   title_str - Title for the plot

figure;
imagesc(map);
colormap(gray);
hold on;

% Plot path
if ~isempty(path)
    plot(path(:, 1), path(:, 2), 'b-', 'LineWidth', 2);
    plot(path(1, 1), path(1, 2), 'go', 'MarkerSize', 10, 'MarkerFaceColor', 'g');
    plot(path(end, 1), path(end, 2), 'r*', 'MarkerSize', 15);
end

title(title_str);
xlabel('X');
ylabel('Y');
axis equal;
grid on;
hold off;

end

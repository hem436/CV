function map = generate_sparse_map(width, height)
%% Generate sparse obstacle map (50x35)
% Sparse map with few obstacles

map = zeros(height, width);

% Add some sparse obstacles
% Vertical walls
map(5:10, 15) = 1;
map(20:25, 30) = 1;

% Horizontal walls
map(15, 10:20) = 1;
map(28, 35:45) = 1;

% Scattered obstacles
map(12, 8) = 1;
map(18, 25) = 1;
map(22, 42) = 1;
map(30, 5) = 1;
map(8, 40) = 1;

% Small clusters
for i = 35:37
    for j = 15:17
        map(i, j) = 1;
    end
end

end

function map = generate_dense_map(width, height)
%% Generate dense obstacle map (50x35)
% Dense map with many obstacles

map = zeros(height, width);

% Dense vertical walls
map(2:8, 10) = 1;
map(15:22, 15) = 1;
map(5:12, 25) = 1;
map(20:28, 35) = 1;

% Dense horizontal walls
map(10, 8:18) = 1;
map(20, 20:35) = 1;
map(28, 5:15) = 1;
map(5, 30:45) = 1;

% Diagonal-like walls
for i = 1:10
    map(5+i, 20+i) = 1;
end

% Dense obstacle clusters
for i = 12:16
    for j = 5:8
        map(i, j) = 1;
    end
end

for i = 25:30
    for j = 40:48
        map(i, j) = 1;
    end
end

for i = 8:12
    for j = 32:38
        map(i, j) = 1;
    end
end

% Additional scattered obstacles
obstacle_positions = [3, 12; 14, 18; 25, 22; 30, 10; 18, 40; ...
                      7, 35; 22, 8; 11, 30; 26, 45; 15, 5];

for idx = 1:size(obstacle_positions, 1)
    x = obstacle_positions(idx, 1);
    y = obstacle_positions(idx, 2);
    % Add small obstacle cluster
    for i = max(1, y-1):min(height, y+1)
        for j = max(1, x-1):min(width, x+1)
            map(i, j) = 1;
        end
    end
end

end

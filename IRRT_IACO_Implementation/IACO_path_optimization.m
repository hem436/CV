function optimized_path = IACO_path_optimization(map, path, params)
%% Improved Ant Colony Optimization for path refinement
% 
% Inputs:
%   map    - Occupancy grid
%   path   - Initial path from RRT*
%   params - ACO parameters (num_ants, Nmax, alpha, beta, rho)
%
% Outputs:
%   optimized_path - Smoothed and optimized path

num_ants = params.num_ants;
Nmax = params.Nmax;
alpha = params.alpha;      % Pheromone weight
beta = params.beta;        % Heuristic weight
rho = params.rho;          % Evaporation factor

% Path waypoints (segment the path for ACO)
waypoints = discretize_path(path, size(map,1));

n_waypoints = length(waypoints);

% Initialize pheromone matrix
tau = ones(n_waypoints, n_waypoints) * 0.1;  % Initial pheromone
eta = ones(n_waypoints, n_waypoints);        % Visibility/heuristic

% Calculate heuristic values (inverse distance)
for i = 1:n_waypoints
    for j = 1:n_waypoints
        if i ~= j
            dist = norm(waypoints(i,:) - waypoints(j,:));
            if dist > 0
                eta(i,j) = 1 / dist;
            else
                eta(i,j) = 0;
            end
        end
    end
end

best_path = path;
best_length = calculate_path_length(path);

% ACO iterations
for iteration = 1:Nmax
    ant_paths = {};
    ant_lengths = [];
    
    % Generate solutions for each ant
    for ant = 1:num_ants
        % Build path using pheromone and heuristic
        current = 1;  % Start at first waypoint
        ant_path = waypoints(current, :);
        visited = false(1, n_waypoints);
        visited(current) = true;
        
        % Greedy+stochastic selection
        while sum(visited) < n_waypoints
            % Calculate probabilities
            unvisited = find(~visited);
            probs = zeros(1, length(unvisited));
            
            for idx = 1:length(unvisited)
                j = unvisited(idx);
                probs(idx) = (tau(current, j)^alpha) * (eta(current, j)^beta);
            end
            
            % Normalize
            if sum(probs) > 0
                probs = probs / sum(probs);
            else
                probs = ones(1, length(unvisited)) / length(unvisited);
            end
            
            % Select next waypoint
            [~, selected_idx] = max(probs);
            next = unvisited(selected_idx);
            
            % Check if segment is collision-free
            segment_valid = ~check_collision(map, waypoints(current,:), waypoints(next,:));
            
            if segment_valid
                ant_path = [ant_path; waypoints(next, :)];
                visited(next) = true;
                current = next;
            else
                % If direct path blocked, skip waypoint
                visited(next) = true;
            end
        end
        
        % Add goal point
        ant_path = [ant_path; waypoints(end, :)];
        
        ant_paths{ant} = ant_path;
        ant_lengths = [ant_lengths, calculate_path_length(ant_path)];
    end
    
    % Find best path in this iteration
    [min_length, best_ant] = min(ant_lengths);
    
    % Update global best
    if min_length < best_length
        best_path = ant_paths{best_ant};
        best_length = min_length;
    end
    
    % Pheromone update
    % Evaporation
    tau = tau * (1 - rho);
    
    % Add pheromone for best path
    best_ant_path = ant_paths{best_ant};
    for i = 1:size(best_ant_path,1)-1
        % Find closest waypoints to path segments
        [~, wp_i] = min(pdist2(waypoints, best_ant_path(i,:)));
        [~, wp_j] = min(pdist2(waypoints, best_ant_path(i+1,:)));
        
        delta_tau = 1 / min_length;
        tau(wp_i, wp_j) = tau(wp_i, wp_j) + delta_tau;
        tau(wp_j, wp_i) = tau(wp_j, wp_i) + delta_tau;
    end
end

optimized_path = smooth_path(best_path, map);

end

function waypoints = discretize_path(path, grid_size)
    % Discretize path into waypoints
    
    waypoints = path;
    
    % Reduce waypoints by removing collinear points
    kept_idx = [1];
    for i = 2:size(path,1)-1
        % Check if point is collinear with neighbors
        p1 = path(i-1, :);
        p2 = path(i, :);
        p3 = path(i+1, :);
        
        % Cross product to check collinearity
        v1 = p2 - p1;
        v2 = p3 - p1;
        cross = v1(1)*v2(2) - v1(2)*v2(1);
        
        if abs(cross) > 0.1  % Not collinear
            kept_idx = [kept_idx, i];
        end
    end
    kept_idx = [kept_idx, size(path,1)];
    
    waypoints = path(kept_idx, :);
end

function smoothed = smooth_path(path, map)
    % Path smoothing using straight line shortcuts
    
    smoothed = path;
    improved = true;
    
    while improved
        improved = false;
        new_path = smoothed;
        
        for i = 1:size(smoothed,1)-2
            % Try to shortcut from i to i+2
            if ~check_collision(map, smoothed(i,:), smoothed(i+2,:))
                new_path = [smoothed(1:i,:); smoothed(i+2:end,:)];
                smoothed = new_path;
                improved = true;
                break;
            end
        end
    end
end

function collision = check_collision(map, p1, p2)
    % Check collision along line segment
    
    points = bresenham_line(p1(1), p1(2), p2(1), p2(2));
    
    collision = false;
    for i = 1:size(points, 1)
        x = round(points(i, 1));
        y = round(points(i, 2));
        
        if x < 1 || x > size(map, 2) || y < 1 || y > size(map, 1)
            collision = true;
            break;
        end
        
        if map(y, x) == 1
            collision = true;
            break;
        end
    end
end

function points = bresenham_line(x0, y0, x1, y1)
    % Bresenham line algorithm
    
    x0 = round(x0);
    y0 = round(y0);
    x1 = round(x1);
    y1 = round(y1);
    
    dx = abs(x1 - x0);
    dy = abs(y1 - y0);
    sx = sign(x1 - x0);
    sy = sign(y1 - y0);
    
    if dx > dy
        err = dx / 2.0;
        x = x0;
        y = y0;
        points = [x, y];
        while x ~= x1
            err = err - dy;
            if err < 0
                y = y + sy;
                err = err + dx;
            end
            x = x + sx;
            points = [points; x, y];
        end
    else
        err = dy / 2.0;
        x = x0;
        y = y0;
        points = [x, y];
        while y ~= y1
            err = err - dx;
            if err < 0
                x = x + sx;
                err = err + dy;
            end
            y = y + sy;
            points = [points; x, y];
        end
    end
end


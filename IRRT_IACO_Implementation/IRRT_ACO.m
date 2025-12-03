function [path, tree] = IRRT_ACO(map, start, goal, params)
%% IRRT* + ACO Algorithm (without improvement)
% 
% Inputs:
%   map    - Occupancy grid
%   start  - Starting position
%   goal   - Goal position
%   params - Algorithm parameters
%
% Outputs:
%   path   - Planned path
%   tree   - RRT* tree

tree.nodes = [start; goal];
tree.edges = [];
tree.costs = [0; Inf];

n_iter = params.n;
step_size = params.step;
reconnect_radius = params.s;

% Build IRRT* tree
for iter = 1:n_iter
    if rand() < 0.1
        q_rand = goal;
    else
        q_rand = [1 + (size(map,2)-1)*rand(), 1 + (size(map,1)-1)*rand()];
    end
    
    distances = pdist2(tree.nodes, q_rand);
    [~, nearest_idx] = min(distances);
    q_nearest = tree.nodes(nearest_idx, :);
    
    direction = q_rand - q_nearest;
    distance = norm(direction);
    if distance > 0
        direction = direction / distance;
    end
    q_new = q_nearest + step_size * direction;
    
    if check_collision(map, q_nearest, q_new)
        continue;
    end
    
    new_idx = size(tree.nodes, 1) + 1;
    tree.nodes(new_idx, :) = q_new;
    
    distances = pdist2(tree.nodes, q_new);
    nearby_idx = find(distances < reconnect_radius);
    
    min_cost = Inf;
    best_parent = nearest_idx;
    
    for nb_idx = nearby_idx'
        if nb_idx == new_idx
            continue;
        end
        cost = tree.costs(nb_idx) + norm(tree.nodes(nb_idx, :) - q_new);
        if cost < min_cost && ~check_collision(map, tree.nodes(nb_idx, :), q_new)
            min_cost = cost;
            best_parent = nb_idx;
        end
    end
    
    tree.edges = [tree.edges; best_parent, new_idx];
    tree.costs(new_idx) = min_cost;
    
    for nb_idx = nearby_idx'
        if nb_idx == new_idx || nb_idx == best_parent
            continue;
        end
        new_cost = tree.costs(new_idx) + norm(tree.nodes(nb_idx, :) - q_new);
        if new_cost < tree.costs(nb_idx) && ~check_collision(map, q_new, tree.nodes(nb_idx, :))
            old_parent = find(tree.edges(:, 2) == nb_idx);
            if ~isempty(old_parent)
                tree.edges(old_parent, 1) = new_idx;
                tree.costs(nb_idx) = new_cost;
            end
        end
    end
end

[initial_path, ~] = find_path_in_tree(tree, 1, 2);

if isempty(initial_path)
    path = [];
    return;
end

% Apply standard ACO
num_ants = params.num_ants;
Nmax = params.Nmax;
alpha = params.alpha;
beta = params.beta;
rho = params.rho;

waypoints = discretize_path(initial_path, size(map,1));
n_waypoints = length(waypoints);

tau = ones(n_waypoints, n_waypoints) * 0.1;
eta = ones(n_waypoints, n_waypoints);

for i = 1:n_waypoints
    for j = 1:n_waypoints
        if i ~= j
            dist = norm(waypoints(i,:) - waypoints(j,:));
            if dist > 0
                eta(i,j) = 1 / dist;
            end
        end
    end
end

best_path = initial_path;
best_length = calculate_path_length(initial_path);

for iteration = 1:Nmax
    ant_paths = {};
    ant_lengths = [];
    
    for ant = 1:num_ants
        current = 1;
        ant_path = waypoints(current, :);
        visited = false(1, n_waypoints);
        visited(current) = true;
        
        while sum(visited) < n_waypoints
            unvisited = find(~visited);
            probs = zeros(1, length(unvisited));
            
            for idx = 1:length(unvisited)
                j = unvisited(idx);
                probs(idx) = (tau(current, j)^alpha) * (eta(current, j)^beta);
            end
            
            if sum(probs) > 0
                probs = probs / sum(probs);
            else
                probs = ones(1, length(unvisited)) / length(unvisited);
            end
            
            [~, selected_idx] = max(probs);
            next = unvisited(selected_idx);
            
            segment_valid = ~check_collision(map, waypoints(current,:), waypoints(next,:));
            
            if segment_valid
                ant_path = [ant_path; waypoints(next, :)];
                visited(next) = true;
                current = next;
            else
                visited(next) = true;
            end
        end
        
        ant_path = [ant_path; waypoints(end, :)];
        ant_paths{ant} = ant_path;
        ant_lengths = [ant_lengths, calculate_path_length(ant_path)];
    end
    
    [min_length, best_ant] = min(ant_lengths);
    
    if min_length < best_length
        best_path = ant_paths{best_ant};
        best_length = min_length;
    end
    
    tau = tau * (1 - rho);
    
    best_ant_path = ant_paths{best_ant};
    for i = 1:size(best_ant_path,1)-1
        [~, wp_i] = min(pdist2(waypoints, best_ant_path(i,:)));
        [~, wp_j] = min(pdist2(waypoints, best_ant_path(i+1,:)));
        
        delta_tau = 1 / min_length;
        tau(wp_i, wp_j) = tau(wp_i, wp_j) + delta_tau;
        tau(wp_j, wp_i) = tau(wp_j, wp_i) + delta_tau;
    end
end

path = smooth_path(best_path, map);

end

function waypoints = discretize_path(path, grid_size)
    waypoints = path;
    kept_idx = [1];
    for i = 2:size(path,1)-1
        p1 = path(i-1, :);
        p2 = path(i, :);
        p3 = path(i+1, :);
        v1 = p2 - p1;
        v2 = p3 - p1;
        cross = v1(1)*v2(2) - v1(2)*v2(1);
        if abs(cross) > 0.1
            kept_idx = [kept_idx, i];
        end
    end
    kept_idx = [kept_idx, size(path,1)];
    waypoints = path(kept_idx, :);
end

function smoothed = smooth_path(path, map)
    smoothed = path;
    improved = true;
    while improved
        improved = false;
        new_path = smoothed;
        for i = 1:size(smoothed,1)-2
            if ~check_collision(map, smoothed(i,:), smoothed(i+2,:))
                new_path = [smoothed(1:i,:); smoothed(i+2:end,:)];
                smoothed = new_path;
                improved = true;
                break;
            end
        end
    end
end

function [path, cost] = find_path_in_tree(tree, start_idx, goal_idx)
    path = [];
    cost = Inf;
    visited = false(size(tree.nodes, 1), 1);
    parent = zeros(size(tree.nodes, 1), 1);
    queue = start_idx;
    visited(start_idx) = true;
    
    while ~isempty(queue)
        current = queue(1);
        queue(1) = [];
        
        if current == goal_idx
            path_idx = goal_idx;
            path = tree.nodes(path_idx, :);
            while parent(path_idx) ~= 0
                path_idx = parent(path_idx);
                path = [tree.nodes(path_idx, :); path];
            end
            cost = tree.costs(goal_idx);
            return;
        end
        
        children = find(tree.edges(:, 1) == current);
        for child_edge = children'
            child_idx = tree.edges(child_edge, 2);
            if ~visited(child_idx)
                visited(child_idx) = true;
                parent(child_idx) = current;
                queue = [queue, child_idx];
            end
        end
    end
end

function collision = check_collision(map, p1, p2)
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
                err = err + dy;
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

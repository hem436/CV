function [path, tree] = IRRT_IACO(map, start, goal, params)
%% IRRT* + IACO Combined Algorithm
% Improved RRT* with Improved Ant Colony Optimization
% 
% Inputs:
%   map    - Occupancy grid (1 = obstacle, 0 = free)
%   start  - Starting position [x, y]
%   goal   - Goal position [x, y]
%   params - Parameters struct
%
% Outputs:
%   path   - Final optimized path
%   tree   - RRT* tree information

% Initialize RRT* tree
tree.nodes = [start; goal];  % Add start and goal nodes
tree.edges = [];
tree.costs = [0; Inf];  % Cost to reach each node

% RRT* parameters
n_iter = params.n;
step_size = params.step;
reconnect_radius = params.s;
dynamic_range = params.d;

% Generate tree using IRRT*
fprintf('    Building IRRT* tree...\n');
for iter = 1:n_iter
    % Sample random node (informed sampling)
    if iter == 1
        q_rand = goal;
    else
        % Biased sampling toward goal
        if rand() < 0.1
            q_rand = goal;
        else
            q_rand = sample_node_informed(map, size(map,1), size(map,2), tree.nodes);
        end
    end
    
    % Find nearest node
    distances = pdist2(tree.nodes, q_rand);
    [~, nearest_idx] = min(distances);
    q_nearest = tree.nodes(nearest_idx, :);
    
    % Steer toward random node
    direction = q_rand - q_nearest;
    distance = norm(direction);
    if distance > 0
        direction = direction / distance;
    end
    q_new = q_nearest + step_size * direction;
    
    % Check collision
    if check_collision(map, q_nearest, q_new)
        continue;
    end
    
    % Find all nodes within reconnection radius
    distances = pdist2(tree.nodes, q_new);
    nearby_idx = find(distances < reconnect_radius);
    
    % Add new node
    new_node_idx = size(tree.nodes, 1) + 1;
    tree.nodes(new_node_idx, :) = q_new;
    
    % Find best parent
    min_cost = Inf;
    best_parent = nearest_idx;
    
    for nb_idx = nearby_idx'
        if nb_idx == new_node_idx
            continue;
        end
        cost = tree.costs(nb_idx) + norm(tree.nodes(nb_idx, :) - q_new);
        if cost < min_cost && ~check_collision(map, tree.nodes(nb_idx, :), q_new)
            min_cost = cost;
            best_parent = nb_idx;
        end
    end
    
    % Add edge
    tree.edges = [tree.edges; best_parent, new_node_idx];
    tree.costs(new_node_idx) = min_cost;
    
    % Rewire connections
    for nb_idx = nearby_idx'
        if nb_idx == new_node_idx || nb_idx == best_parent
            continue;
        end
        new_cost = tree.costs(new_node_idx) + norm(tree.nodes(nb_idx, :) - q_new);
        if new_cost < tree.costs(nb_idx) && ~check_collision(map, q_new, tree.nodes(nb_idx, :))
            % Update parent and cost
            old_parent = find(tree.edges(:, 2) == nb_idx);
            if ~isempty(old_parent)
                tree.edges(old_parent, 1) = new_node_idx;
                tree.costs(nb_idx) = new_cost;
            end
        end
    end
    
    if mod(iter, 100) == 0
        fprintf('    IRRT* iteration: %d/%d, tree size: %d\n', iter, n_iter, size(tree.nodes, 1));
    end
end

% Find path from start to goal
fprintf('    Searching for initial path...\n');
[initial_path, ~] = find_path_in_tree(tree, 1, 2);  % 1=start, 2=goal

if isempty(initial_path)
    % If no path found, return empty
    path = [];
    return;
end

% Apply IACO for path refinement
fprintf('    Optimizing path with IACO...\n');
path = IACO_path_optimization(map, initial_path, params);

if isempty(path)
    path = initial_path;
end

end

function node = sample_node_informed(map, width, height, existing_nodes)
    % Informed sampling strategy for RRT*
    % Sample with bias toward unexplored regions
    
    if rand() < 0.3
        % Sample in promising regions (near goal)
        node = [1 + (width-1)*rand(), 1 + (height-1)*rand()];
    else
        % Sample uniformly
        node = [1 + (width-1)*rand(), 1 + (height-1)*rand()];
    end
    
    % Ensure within bounds
    node = max(1, min([width, height], node));
end

function collision = check_collision(map, p1, p2)
    % Check collision along line segment
    
    % Use Bresenham line algorithm
    points = bresenham_line(p1(1), p1(2), p2(1), p2(2));
    
    collision = false;
    for i = 1:size(points, 1)
        x = round(points(i, 1));
        y = round(points(i, 2));
        
        % Check bounds
        if x < 1 || x > size(map, 2) || y < 1 || y > size(map, 1)
            collision = true;
            break;
        end
        
        % Check occupancy
        if map(y, x) == 1  % Obstacle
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

function [path, cost] = find_path_in_tree(tree, start_idx, goal_idx)
    % Find path from start to goal in RRT* tree using BFS
    
    path = [];
    cost = Inf;
    
    % Simple search: find if goal is reachable
    visited = false(size(tree.nodes, 1), 1);
    parent = zeros(size(tree.nodes, 1), 1);
    
    % BFS from start to goal
    queue = start_idx;
    visited(start_idx) = true;
    
    while ~isempty(queue)
        current = queue(1);
        queue(1) = [];
        
        if current == goal_idx
            % Reconstruct path
            path_idx = goal_idx;
            path = tree.nodes(path_idx, :);
            while parent(path_idx) ~= 0
                path_idx = parent(path_idx);
                path = [tree.nodes(path_idx, :); path];
            end
            cost = tree.costs(goal_idx);
            return;
        end
        
        % Find children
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


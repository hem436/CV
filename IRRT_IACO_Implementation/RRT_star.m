function [path, tree] = RRT_star(map, start, goal, params)
%% RRT* Algorithm (baseline for comparison)
% 
% Inputs:
%   map    - Occupancy grid
%   start  - Starting position
%   goal   - Goal position
%   params - Parameters (n, step, s, d)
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

for iter = 1:n_iter
    % Random sampling
    if rand() < 0.1
        q_rand = goal;
    else
        q_rand = [1 + (size(map,2)-1)*rand(), 1 + (size(map,1)-1)*rand()];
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
    
    % Add new node
    new_idx = size(tree.nodes, 1) + 1;
    tree.nodes(new_idx, :) = q_new;
    
    % Find nodes within radius
    distances = pdist2(tree.nodes, q_new);
    nearby_idx = find(distances < reconnect_radius);
    
    % Find best parent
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
    
    % Add edge
    tree.edges = [tree.edges; best_parent, new_idx];
    tree.costs(new_idx) = min_cost;
    
    % Rewire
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

[path, ~] = find_path_in_tree(tree, 1, 2);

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

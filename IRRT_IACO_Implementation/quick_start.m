%% IRRT*+IACO Quick Start Guide
% This script demonstrates basic usage of the IRRT*+IACO algorithm

clear all; close all; clc;

fprintf('====================================\n');
fprintf('IRRT*+IACO QUICK START GUIDE\n');
fprintf('====================================\n\n');

%% Step 1: Generate Maps
fprintf('Step 1: Generating test maps (50x35)...\n');
sparse_map = generate_sparse_map(50, 35);
dense_map = generate_dense_map(50, 35);
fprintf('  ✓ Sparse map generated\n');
fprintf('  ✓ Dense map generated\n\n');

%% Step 2: Configure Parameters
fprintf('Step 2: Setting algorithm parameters...\n');
params.n = 1000;              % IRRT* iterations
params.step = 3;              % Step size
params.s = 6;                 % Reconnection radius
params.d = 6;                 % Dynamic range

params.num_ants = 20;         % ACO ants
params.Nmax = 50;             % ACO iterations
params.alpha = 1;             % Pheromone weight
params.beta = 3;              % Heuristic weight
params.rho = 0.1;             % Evaporation factor

fprintf('  ✓ IRRT* parameters set: n=%d, step=%d, s=%d, d=%d\n', ...
    params.n, params.step, params.s, params.d);
fprintf('  ✓ IACO parameters set: ants=%d, Nmax=%d, α=%.1f, β=%.1f, ρ=%.2f\n\n', ...
    params.num_ants, params.Nmax, params.alpha, params.beta, params.rho);

%% Step 3: Run Single Test Case
fprintf('Step 3: Running single test case...\n');
fprintf('  Map: Dense\n');
fprintf('  Start: (4, 6)\n');
fprintf('  Goal: (44, 22)\n\n');

% Run algorithm
[path, tree] = IRRT_IACO(dense_map, [4, 6], [44, 22], params);

if isempty(path)
    fprintf('  ✗ No path found!\n');
else
    % Calculate metrics
    path_length = calculate_path_length(path);
    smoothness = calculate_smoothness(path);
    
    fprintf('  ✓ Path found successfully!\n');
    fprintf('    - Path length: %.4f grid units\n', path_length);
    fprintf('    - Path smoothness: %.4f degrees\n', smoothness);
    fprintf('    - Number of waypoints: %d\n\n', size(path, 1));
    
    % Visualize
    visualize_path(dense_map, path, 'IRRT*+IACO Path Planning Result');
end

%% Step 4: Compare Algorithms
fprintf('Step 4: Comparing algorithms...\n\n');

test_start = [4, 6];
test_goal = [44, 22];

fprintf('Running 3 simulations for each algorithm...\n');

rrt_star_lengths = [];
irrt_lengths = [];
irrt_aco_lengths = [];
irrt_iaco_lengths = [];

for sim = 1:3
    fprintf('  Simulation %d/3... ', sim);
    
    % RRT*
    [path_rrt, ~] = RRT_star(dense_map, test_start, test_goal, params);
    if ~isempty(path_rrt)
        rrt_star_lengths = [rrt_star_lengths, calculate_path_length(path_rrt)];
    end
    
    % IRRT*
    [path_irrt, ~] = IRRT(dense_map, test_start, test_goal, params);
    if ~isempty(path_irrt)
        irrt_lengths = [irrt_lengths, calculate_path_length(path_irrt)];
    end
    
    % IRRT*+ACO
    [path_irrt_aco, ~] = IRRT_ACO(dense_map, test_start, test_goal, params);
    if ~isempty(path_irrt_aco)
        irrt_aco_lengths = [irrt_aco_lengths, calculate_path_length(path_irrt_aco)];
    end
    
    % IRRT*+IACO
    [path_irrt_iaco, ~] = IRRT_IACO(dense_map, test_start, test_goal, params);
    if ~isempty(path_irrt_iaco)
        irrt_iaco_lengths = [irrt_iaco_lengths, calculate_path_length(path_irrt_iaco)];
    end
    
    fprintf('✓\n');
end

%% Display Results
fprintf('\n========================================\n');
fprintf('COMPARISON RESULTS (Average Path Length)\n');
fprintf('========================================\n\n');

fprintf('RRT*:         %.4f ± %.4f\n', mean(rrt_star_lengths), std(rrt_star_lengths));
fprintf('IRRT*:        %.4f ± %.4f  (%.2f%% improvement)\n', ...
    mean(irrt_lengths), std(irrt_lengths), ...
    (mean(rrt_star_lengths) - mean(irrt_lengths)) / mean(rrt_star_lengths) * 100);
fprintf('IRRT*+ACO:    %.4f ± %.4f  (%.2f%% improvement)\n', ...
    mean(irrt_aco_lengths), std(irrt_aco_lengths), ...
    (mean(rrt_star_lengths) - mean(irrt_aco_lengths)) / mean(rrt_star_lengths) * 100);
fprintf('IRRT*+IACO:   %.4f ± %.4f  (%.2f%% improvement)\n\n', ...
    mean(irrt_iaco_lengths), std(irrt_iaco_lengths), ...
    (mean(rrt_star_lengths) - mean(irrt_iaco_lengths)) / mean(rrt_star_lengths) * 100);

%% Plot Comparison
figure('Position', [100, 100, 1000, 400]);

subplot(1, 2, 1);
lengths_data = {rrt_star_lengths, irrt_lengths, irrt_aco_lengths, irrt_iaco_lengths};
boxplot(lengths_data, 'Labels', {'RRT*', 'IRRT*', 'IRRT*+ACO', 'IRRT*+IACO'});
ylabel('Path Length (grid units)');
title('Algorithm Comparison - Path Length');
grid on;

subplot(1, 2, 2);
algorithms = {'RRT*', 'IRRT*', 'IRRT*+ACO', 'IRRT*+IACO'};
avg_lengths = [mean(rrt_star_lengths), mean(irrt_lengths), ...
               mean(irrt_aco_lengths), mean(irrt_iaco_lengths)];
bar(avg_lengths, 'FaceColor', [0.7 0.7 0.9]);
set(gca, 'XTickLabel', algorithms);
ylabel('Average Path Length');
title('Average Performance');
grid on;

sgtitle('Quick Start: Algorithm Comparison', 'FontSize', 12, 'FontWeight', 'bold');

fprintf('========================================\n');
fprintf('✓ Quick start complete!\n\n');
fprintf('Next steps:\n');
fprintf('  1. Run main.m for full experiments\n');
fprintf('  2. Run visualize_results.m for detailed analysis\n');
fprintf('  3. Check README.md for more information\n');
fprintf('========================================\n');

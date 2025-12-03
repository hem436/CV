%% IRRT* + IACO Path Planning Algorithm
% Implementation based on: "Dynamic Path Planning for Mobile Robots Based on 
% Improved RRT* and DWA Algorithms"
% Static Environment Simulation with 50x35 maps

clear all; close all; clc;

%% Parameters Configuration
% IRRT* Parameters
params.n = 1000;              % Number of iterations
params.step = 3;              % Step size
params.s = 6;                 % Reconnection radius
params.d = 6;                 % Dynamic range parameter

% IACO Parameters
params.num_ants = 20;         % Number of ants
params.Nmax = 50;             % Maximum ACO iterations
params.alpha = 1;             % Pheromone weight
params.beta = 3;              % Heuristic weight
params.rho = 0.1;             % Evaporation factor

% Map parameters
map_width = 50;
map_height = 35;

%% Test Cases Definition
% Sparse map test cases
sparse_tests = struct();
sparse_tests(1).name = 'sparse1';
sparse_tests(1).start = [4, 6];
sparse_tests(1).goal = [44, 22];

sparse_tests(2).name = 'sparse2';
sparse_tests(2).start = [4, 21];
sparse_tests(2).goal = [30, 6];

sparse_tests(3).name = 'sparse3';
sparse_tests(3).start = [15, 6];
sparse_tests(3).goal = [30, 22];

% Dense map test cases
dense_tests = struct();
dense_tests(1).name = 'dense1';
dense_tests(1).start = [4, 6];
dense_tests(1).goal = [44, 22];

dense_tests(2).name = 'dense2';
dense_tests(2).start = [9, 25];
dense_tests(2).goal = [37, 3];

dense_tests(3).name = 'dense3';
dense_tests(3).start = [13, 5];
dense_tests(3).goal = [28, 22];

%% Generate Maps
fprintf('Generating sparse and dense maps...\n');
sparse_map = generate_sparse_map(map_width, map_height);
dense_map = generate_dense_map(map_width, map_height);

%% Experiment 1: IRRT*+IACO vs PQ-RRT* on different maps
fprintf('\n========================================\n');
fprintf('EXPERIMENT 1: IRRT*+IACO vs PQ-RRT*\n');
fprintf('========================================\n');

num_simulations = 10;

% Results storage
sparse_results = struct();
dense_results = struct();

%% Run Sparse Map Tests
fprintf('\nRunning SPARSE MAP tests...\n');
for test_idx = 1:length(sparse_tests)
    test = sparse_tests(test_idx);
    fprintf('\n%s: Start[%d, %d] -> Goal[%d, %d]\n', ...
        test.name, test.start(1), test.start(2), test.goal(1), test.goal(2));
    
    irrt_lengths = [];
    irrt_smoothness = [];
    
    for sim = 1:num_simulations
        [path, ~] = IRRT_IACO(sparse_map, test.start, test.goal, params);
        if ~isempty(path)
            irrt_lengths = [irrt_lengths; calculate_path_length(path)];
            irrt_smoothness = [irrt_smoothness; calculate_smoothness(path)];
        end
    end
    
    sparse_results(test_idx).name = test.name;
    sparse_results(test_idx).avg_length = mean(irrt_lengths);
    sparse_results(test_idx).std_length = std(irrt_lengths);
    sparse_results(test_idx).avg_smoothness = mean(irrt_smoothness);
    sparse_results(test_idx).std_smoothness = std(irrt_smoothness);
    sparse_results(test_idx).paths = [];
    
    fprintf('  Avg Length: %.4f ± %.4f\n', ...
        sparse_results(test_idx).avg_length, sparse_results(test_idx).std_length);
    fprintf('  Avg Smoothness: %.4f ± %.4f\n', ...
        sparse_results(test_idx).avg_smoothness, sparse_results(test_idx).std_smoothness);
end

%% Run Dense Map Tests
fprintf('\nRunning DENSE MAP tests...\n');
for test_idx = 1:length(dense_tests)
    test = dense_tests(test_idx);
    fprintf('\n%s: Start[%d, %d] -> Goal[%d, %d]\n', ...
        test.name, test.start(1), test.start(2), test.goal(1), test.goal(2));
    
    irrt_lengths = [];
    irrt_smoothness = [];
    
    for sim = 1:num_simulations
        [path, ~] = IRRT_IACO(dense_map, test.start, test.goal, params);
        if ~isempty(path)
            irrt_lengths = [irrt_lengths; calculate_path_length(path)];
            irrt_smoothness = [irrt_smoothness; calculate_smoothness(path)];
        end
    end
    
    dense_results(test_idx).name = test.name;
    dense_results(test_idx).avg_length = mean(irrt_lengths);
    dense_results(test_idx).std_length = std(irrt_lengths);
    dense_results(test_idx).avg_smoothness = mean(irrt_smoothness);
    dense_results(test_idx).std_smoothness = std(irrt_smoothness);
    dense_results(test_idx).paths = [];
    
    fprintf('  Avg Length: %.4f ± %.4f\n', ...
        dense_results(test_idx).avg_length, dense_results(test_idx).std_length);
    fprintf('  Avg Smoothness: %.4f ± %.4f\n', ...
        dense_results(test_idx).avg_smoothness, dense_results(test_idx).std_smoothness);
end

%% Experiment 2: Comparison of RRT*, IRRT*, IRRT*+ACO, IRRT*+IACO
fprintf('\n========================================\n');
fprintf('EXPERIMENT 2: Algorithm Comparison\n');
fprintf('========================================\n');

% Use dense map with dense1 test case
test = dense_tests(1);
fprintf('\n%s: Start[%d, %d] -> Goal[%d, %d]\n', ...
    test.name, test.start(1), test.start(2), test.goal(1), test.goal(2));

sim_time = 30;  % 30 seconds per simulation
params_time.time_limit = sim_time;
params_time.n = 1000;
params_time.step = params.step;
params_time.s = params.s;
params_time.d = params.d;

rrt_results = struct('lengths', [], 'smoothness', []);
irrt_results = struct('lengths', [], 'smoothness', []);
irrt_aco_results = struct('lengths', [], 'smoothness', []);
irrt_iaco_results = struct('lengths', [], 'smoothness', []);

for sim = 1:num_simulations
    fprintf('  Simulation %d/%d\n', sim, num_simulations);
    
    % RRT*
    [path_rrt, ~] = RRT_star(dense_map, test.start, test.goal, params_time);
    if ~isempty(path_rrt)
        rrt_results.lengths = [rrt_results.lengths; calculate_path_length(path_rrt)];
        rrt_results.smoothness = [rrt_results.smoothness; calculate_smoothness(path_rrt)];
    end
    
    % IRRT*
    [path_irrt, ~] = IRRT(dense_map, test.start, test.goal, params_time);
    if ~isempty(path_irrt)
        irrt_results.lengths = [irrt_results.lengths; calculate_path_length(path_irrt)];
        irrt_results.smoothness = [irrt_results.smoothness; calculate_smoothness(path_irrt)];
    end
    
    % IRRT* + ACO
    params_aco = params;
    params_aco.time_limit = sim_time;
    [path_irrt_aco, ~] = IRRT_ACO(dense_map, test.start, test.goal, params_aco);
    if ~isempty(path_irrt_aco)
        irrt_aco_results.lengths = [irrt_aco_results.lengths; calculate_path_length(path_irrt_aco)];
        irrt_aco_results.smoothness = [irrt_aco_results.smoothness; calculate_smoothness(path_irrt_aco)];
    end
    
    % IRRT* + IACO
    [path_irrt_iaco, ~] = IRRT_IACO(dense_map, test.start, test.goal, params);
    if ~isempty(path_irrt_iaco)
        irrt_iaco_results.lengths = [irrt_iaco_results.lengths; calculate_path_length(path_irrt_iaco)];
        irrt_iaco_results.smoothness = [irrt_iaco_results.smoothness; calculate_smoothness(path_irrt_iaco)];
    end
end

%% Display Comparison Results
fprintf('\nRRT*:\n');
fprintf('  Avg Length: %.4f ± %.4f\n', mean(rrt_results.lengths), std(rrt_results.lengths));
fprintf('  Avg Smoothness: %.4f ± %.4f\n', mean(rrt_results.smoothness), std(rrt_results.smoothness));

fprintf('\nIRRT*:\n');
fprintf('  Avg Length: %.4f ± %.4f\n', mean(irrt_results.lengths), std(irrt_results.lengths));
fprintf('  Avg Smoothness: %.4f ± %.4f\n', mean(irrt_results.smoothness), std(irrt_results.smoothness));

fprintf('\nIRRT* + ACO:\n');
fprintf('  Avg Length: %.4f ± %.4f\n', mean(irrt_aco_results.lengths), std(irrt_aco_results.lengths));
fprintf('  Avg Smoothness: %.4f ± %.4f\n', mean(irrt_aco_results.smoothness), std(irrt_aco_results.smoothness));

fprintf('\nIRRT* + IACO:\n');
fprintf('  Avg Length: %.4f ± %.4f\n', mean(irrt_iaco_results.lengths), std(irrt_iaco_results.lengths));
fprintf('  Avg Smoothness: %.4f ± %.4f\n', mean(irrt_iaco_results.smoothness), std(irrt_iaco_results.smoothness));

%% Visualization
fprintf('\nGenerating visualizations...\n');

% Plot 1: Sparse map results
figure('Position', [100, 100, 1200, 400]);
subplot(1, 3, 1);
test_names = {sparse_results.name};
lengths = [sparse_results.avg_length];
smoothness = [sparse_results.avg_smoothness];
bar([lengths; smoothness]');
xlabel('Test Case');
ylabel('Metric Value');
title('Sparse Map: Path Length and Smoothness');
legend('Path Length', 'Smoothness');
set(gca, 'XTickLabel', test_names);

% Plot 2: Dense map results
subplot(1, 3, 2);
test_names = {dense_results.name};
lengths = [dense_results.avg_length];
smoothness = [dense_results.avg_smoothness];
bar([lengths; smoothness]');
xlabel('Test Case');
ylabel('Metric Value');
title('Dense Map: Path Length and Smoothness');
legend('Path Length', 'Smoothness');
set(gca, 'XTickLabel', test_names);

% Plot 3: Algorithm comparison
subplot(1, 3, 3);
algorithms = {'RRT*', 'IRRT*', 'IRRT*+ACO', 'IRRT*+IACO'};
avg_lengths = [mean(rrt_results.lengths), mean(irrt_results.lengths), ...
               mean(irrt_aco_results.lengths), mean(irrt_iaco_results.lengths)];
bar(avg_lengths);
set(gca, 'XTickLabel', algorithms);
ylabel('Avg Path Length');
title('Algorithm Comparison (Dense Map)');
grid on;

savefig('experiment_results.fig');
print('experiment_results.png', '-dpng', '-r150');

fprintf('Visualizations saved.\n');

%% Save Results
save('experiment_results.mat', 'sparse_results', 'dense_results', ...
     'rrt_results', 'irrt_results', 'irrt_aco_results', 'irrt_iaco_results', 'params');

fprintf('\nAll experiments completed!\n');

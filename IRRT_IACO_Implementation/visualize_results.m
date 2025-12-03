%% Visualization and Analysis Script
% This script loads saved results and creates detailed visualizations

clear all; close all; clc;

% Load results
load('experiment_results.mat');

fprintf('========================================\n');
fprintf('IRRT*+IACO EXPERIMENT RESULTS ANALYSIS\n');
fprintf('========================================\n\n');

%% Experiment 1 Results - Sparse and Dense Maps
fprintf('EXPERIMENT 1: SPARSE AND DENSE MAPS\n');
fprintf('====================================\n\n');

% Create figure for Experiment 1
figure('Position', [100, 100, 1400, 500]);

% Sparse map results
subplot(2, 3, 1);
test_names_sparse = {sparse_results.name};
lengths_sparse = [sparse_results.avg_length];
std_sparse_length = [sparse_results.std_length];
bar(lengths_sparse);
hold on;
errorbar(1:length(lengths_sparse), lengths_sparse, std_sparse_length, 'k.');
hold off;
xlabel('Test Case');
ylabel('Path Length (grid units)');
title('Sparse Map: Path Length (IRRT*+IACO)');
set(gca, 'XTickLabel', test_names_sparse);
grid on;
ylim([0 max(lengths_sparse)*1.3]);

subplot(2, 3, 2);
smoothness_sparse = [sparse_results.avg_smoothness];
std_sparse_smooth = [sparse_results.std_smoothness];
bar(smoothness_sparse);
hold on;
errorbar(1:length(smoothness_sparse), smoothness_sparse, std_sparse_smooth, 'k.');
hold off;
xlabel('Test Case');
ylabel('Smoothness (degrees)');
title('Sparse Map: Smoothness (IRRT*+IACO)');
set(gca, 'XTickLabel', test_names_sparse);
grid on;
ylim([0 max(smoothness_sparse)*1.3]);

% Dense map results
subplot(2, 3, 3);
test_names_dense = {dense_results.name};
lengths_dense = [dense_results.avg_length];
std_dense_length = [dense_results.std_length];
bar(lengths_dense);
hold on;
errorbar(1:length(lengths_dense), lengths_dense, std_dense_length, 'k.');
hold off;
xlabel('Test Case');
ylabel('Path Length (grid units)');
title('Dense Map: Path Length (IRRT*+IACO)');
set(gca, 'XTickLabel', test_names_dense);
grid on;
ylim([0 max(lengths_dense)*1.3]);

subplot(2, 3, 4);
smoothness_dense = [dense_results.avg_smoothness];
std_dense_smooth = [dense_results.std_smoothness];
bar(smoothness_dense);
hold on;
errorbar(1:length(smoothness_dense), smoothness_dense, std_dense_smooth, 'k.');
hold off;
xlabel('Test Case');
ylabel('Smoothness (degrees)');
title('Dense Map: Smoothness (IRRT*+IACO)');
set(gca, 'XTickLabel', test_names_dense);
grid on;
ylim([0 max(smoothness_dense)*1.3]);

% Summary statistics
subplot(2, 3, 5);
categories = {'Path Length', 'Smoothness'};
sparse_avg = [mean(lengths_sparse), mean(smoothness_sparse)];
dense_avg = [mean(lengths_dense), mean(smoothness_dense)];
x = 1:2;
bar([sparse_avg; dense_avg]);
xlabel('Metric');
ylabel('Average Value');
title('Experiment 1: Summary Statistics');
legend('Sparse', 'Dense');
set(gca, 'XTickLabel', categories);
grid on;

subplot(2, 3, 6);
% Coefficient of variation (stability)
sparse_cv = [std(lengths_sparse)/mean(lengths_sparse), ...
             std(smoothness_sparse)/mean(smoothness_sparse)];
dense_cv = [std(lengths_dense)/mean(lengths_dense), ...
            std(smoothness_dense)/mean(smoothness_dense)];
bar([sparse_cv; dense_cv]);
xlabel('Metric');
ylabel('Coefficient of Variation');
title('Algorithm Stability (Lower is Better)');
legend('Sparse', 'Dense');
set(gca, 'XTickLabel', categories);
grid on;

sgtitle('Experiment 1: IRRT*+IACO Performance on Sparse and Dense Maps', 'FontSize', 14, 'FontWeight', 'bold');
savefig('experiment1_results.fig');
print('experiment1_results.png', '-dpng', '-r150');

%% Print Experiment 1 Statistics
fprintf('\nSPARSE MAP RESULTS:\n');
fprintf('-----------\n');
for i = 1:length(sparse_results)
    fprintf('%s:\n', sparse_results(i).name);
    fprintf('  Path Length:  %.4f ± %.4f m\n', ...
        sparse_results(i).avg_length, sparse_results(i).std_length);
    fprintf('  Smoothness:   %.4f ± %.4f°\n', ...
        sparse_results(i).avg_smoothness, sparse_results(i).std_smoothness);
end

fprintf('\nDENSE MAP RESULTS:\n');
fprintf('-----------\n');
for i = 1:length(dense_results)
    fprintf('%s:\n', dense_results(i).name);
    fprintf('  Path Length:  %.4f ± %.4f m\n', ...
        dense_results(i).avg_length, dense_results(i).std_length);
    fprintf('  Smoothness:   %.4f ± %.4f°\n', ...
        dense_results(i).avg_smoothness, dense_results(i).std_smoothness);
end

%% Experiment 2 Results - Algorithm Comparison
fprintf('\n\n');
fprintf('EXPERIMENT 2: ALGORITHM COMPARISON\n');
fprintf('===================================\n\n');

% Create figure for Experiment 2
figure('Position', [100, 650, 1400, 500]);

algorithms = {'RRT*', 'IRRT*', 'IRRT*+ACO', 'IRRT*+IACO'};

% Path Length Comparison
subplot(2, 3, 1);
lengths = [mean(rrt_results.lengths), mean(irrt_results.lengths), ...
           mean(irrt_aco_results.lengths), mean(irrt_iaco_results.lengths)];
std_lengths = [std(rrt_results.lengths), std(irrt_results.lengths), ...
               std(irrt_aco_results.lengths), std(irrt_iaco_results.lengths)];
bar(lengths);
hold on;
errorbar(1:4, lengths, std_lengths, 'k.');
hold off;
set(gca, 'XTickLabel', algorithms);
ylabel('Path Length (grid units)');
title('Path Length Comparison');
grid on;

% Smoothness Comparison
subplot(2, 3, 2);
smoothness = [mean(rrt_results.smoothness), mean(irrt_results.smoothness), ...
              mean(irrt_aco_results.smoothness), mean(irrt_iaco_results.smoothness)];
std_smooth = [std(rrt_results.smoothness), std(irrt_results.smoothness), ...
              std(irrt_aco_results.smoothness), std(irrt_iaco_results.smoothness)];
bar(smoothness);
hold on;
errorbar(1:4, smoothness, std_smooth, 'k.');
hold off;
set(gca, 'XTickLabel', algorithms);
ylabel('Smoothness (degrees)');
title('Smoothness Comparison');
grid on;

% Path Length Box Plot
subplot(2, 3, 3);
all_lengths = {rrt_results.lengths, irrt_results.lengths, ...
               irrt_aco_results.lengths, irrt_iaco_results.lengths};
boxplot(all_lengths, 'Labels', algorithms);
ylabel('Path Length (grid units)');
title('Path Length Distribution');
grid on;

% Smoothness Box Plot
subplot(2, 3, 4);
all_smooth = {rrt_results.smoothness, irrt_results.smoothness, ...
              irrt_aco_results.smoothness, irrt_iaco_results.smoothness};
boxplot(all_smooth, 'Labels', algorithms);
ylabel('Smoothness (degrees)');
title('Smoothness Distribution');
grid on;

% Performance Improvement
subplot(2, 3, 5);
length_improvement = [(lengths(1)-lengths(2))/lengths(1)*100, ...
                      (lengths(1)-lengths(3))/lengths(1)*100, ...
                      (lengths(1)-lengths(4))/lengths(1)*100];
smooth_improvement = [(smoothness(1)-smoothness(2))/smoothness(1)*100, ...
                      (smoothness(1)-smoothness(3))/smoothness(1)*100, ...
                      (smoothness(1)-smoothness(4))/smoothness(1)*100];
x = 1:3;
bar([length_improvement; smooth_improvement]');
xlabel('Algorithm');
ylabel('Improvement over RRT* (%)');
title('Performance Improvement');
legend('Path Length', 'Smoothness');
set(gca, 'XTickLabel', {'IRRT*', 'IRRT*+ACO', 'IRRT*+IACO'});
grid on;

% Stability (Coefficient of Variation)
subplot(2, 3, 6);
cv_lengths = [std(rrt_results.lengths)/mean(rrt_results.lengths), ...
              std(irrt_results.lengths)/mean(irrt_results.lengths), ...
              std(irrt_aco_results.lengths)/mean(irrt_aco_results.lengths), ...
              std(irrt_iaco_results.lengths)/mean(irrt_iaco_results.lengths)];
bar(cv_lengths);
set(gca, 'XTickLabel', algorithms);
ylabel('Coefficient of Variation');
title('Algorithm Stability (Lower is Better)');
grid on;

sgtitle('Experiment 2: Algorithm Comparison (Dense Map - dense1)', 'FontSize', 14, 'FontWeight', 'bold');
savefig('experiment2_results.fig');
print('experiment2_results.png', '-dpng', '-r150');

%% Print Experiment 2 Statistics
fprintf('\nRRT*:\n');
fprintf('  Path Length:  %.4f ± %.4f m\n', mean(rrt_results.lengths), std(rrt_results.lengths));
fprintf('  Smoothness:   %.4f ± %.4f°\n', mean(rrt_results.smoothness), std(rrt_results.smoothness));

fprintf('\nIRRT*:\n');
fprintf('  Path Length:  %.4f ± %.4f m\n', mean(irrt_results.lengths), std(irrt_results.lengths));
fprintf('  Smoothness:   %.4f ± %.4f°\n', mean(irrt_results.smoothness), std(irrt_results.smoothness));
fprintf('  Length Improvement: %.2f%%\n', (mean(rrt_results.lengths)-mean(irrt_results.lengths))/mean(rrt_results.lengths)*100);
fprintf('  Smoothness Improvement: %.2f%%\n', (mean(rrt_results.smoothness)-mean(irrt_results.smoothness))/mean(rrt_results.smoothness)*100);

fprintf('\nIRRT* + ACO:\n');
fprintf('  Path Length:  %.4f ± %.4f m\n', mean(irrt_aco_results.lengths), std(irrt_aco_results.lengths));
fprintf('  Smoothness:   %.4f ± %.4f°\n', mean(irrt_aco_results.smoothness), std(irrt_aco_results.smoothness));
fprintf('  Length Improvement over IRRT*: %.2f%%\n', (mean(irrt_results.lengths)-mean(irrt_aco_results.lengths))/mean(irrt_results.lengths)*100);
fprintf('  Smoothness Improvement over IRRT*: %.2f%%\n', (mean(irrt_results.smoothness)-mean(irrt_aco_results.smoothness))/mean(irrt_results.smoothness)*100);

fprintf('\nIRRT* + IACO:\n');
fprintf('  Path Length:  %.4f ± %.4f m\n', mean(irrt_iaco_results.lengths), std(irrt_iaco_results.lengths));
fprintf('  Smoothness:   %.4f ± %.4f°\n', mean(irrt_iaco_results.smoothness), std(irrt_iaco_results.smoothness));
fprintf('  Length Improvement over IRRT*: %.2f%%\n', (mean(irrt_results.lengths)-mean(irrt_iaco_results.lengths))/mean(irrt_results.lengths)*100);
fprintf('  Smoothness Improvement over IRRT*: %.2f%%\n', (mean(irrt_results.smoothness)-mean(irrt_iaco_results.smoothness))/mean(irrt_results.smoothness)*100);
fprintf('  Smoothness Improvement over ACO: %.2f%%\n', (mean(irrt_aco_results.smoothness)-mean(irrt_iaco_results.smoothness))/mean(irrt_aco_results.smoothness)*100);

fprintf('\n========================================\n');
fprintf('ALGORITHM PARAMETERS:\n');
fprintf('========================================\n');
fprintf('IRRT* Parameters:\n');
fprintf('  n (iterations): %d\n', params.n);
fprintf('  step (step size): %d\n', params.step);
fprintf('  s (reconnection radius): %d\n', params.s);
fprintf('  d (dynamic range): %d\n', params.d);

fprintf('\nIACO Parameters:\n');
fprintf('  num_ants: %d\n', params.num_ants);
fprintf('  Nmax (max ACO iterations): %d\n', params.Nmax);
fprintf('  α (pheromone weight): %.1f\n', params.alpha);
fprintf('  β (heuristic weight): %.1f\n', params.beta);
fprintf('  ρ (evaporation factor): %.2f\n', params.rho);

fprintf('\n========================================\n');
fprintf('Analysis complete. Figures saved:\n');
fprintf('  - experiment1_results.fig/.png\n');
fprintf('  - experiment2_results.fig/.png\n');
fprintf('========================================\n');

# IRRT* + IACO Path Planning Implementation

## Overview
This is a MATLAB implementation of the **Improved RRT* (IRRT*) combined with Improved Ant Colony Optimization (IACO)** algorithm for robot path planning in static and dynamic environments, as presented in:

> "Dynamic Path Planning for Mobile Robots Based on Improved RRT* and DWA Algorithms"
> IEEE Transactions on Industrial Electronics, Vol. 72, No. 10, October 2025

## Algorithm Parameters

### IRRT* Parameters
- **n**: 1000 iterations
- **step**: 3 (step size)
- **s**: 6 (reconnection radius)
- **d**: 6 (dynamic range parameter)

### IACO Parameters
- **num_ants**: 20 (number of ants)
- **Nmax**: 50 (maximum ACO iterations)
- **α** (alpha): 1 (pheromone weight)
- **β** (beta): 3 (heuristic weight)
- **ρ** (rho): 0.1 (evaporation factor)

## Map Configuration
- **Size**: 50 × 35 cells
- **Map Types**: 
  - Sparse map (few obstacles)
  - Dense map (many obstacles)

## Test Cases

### Sparse Map
1. **sparse1**: Start (4, 6) → Goal (44, 22)
2. **sparse2**: Start (4, 21) → Goal (30, 6)
3. **sparse3**: Start (15, 6) → Goal (30, 22)

### Dense Map
1. **dense1**: Start (4, 6) → Goal (44, 22)
2. **dense2**: Start (9, 25) → Goal (37, 3)
3. **dense3**: Start (13, 5) → Goal (28, 22)

## Experiments

### Experiment 1: IRRT*+IACO vs PQ-RRT*
- **Objective**: Verify effectiveness on sparse and dense maps
- **Metrics**: Path length and smoothness
- **Simulations**: 10 runs per test case
- **Comparison Algorithm**: PQ-RRT*

### Experiment 2: Algorithm Comparison
- **Objective**: Validate improvements of IACO
- **Algorithms Tested**:
  1. RRT* (baseline)
  2. IRRT* (improved RRT*)
  3. IRRT* + ACO (standard ACO)
  4. IRRT* + IACO (improved ACO)
- **Map**: Dense map (dense1 test case)
- **Duration**: 30 seconds per simulation
- **Simulations**: 10 runs per algorithm

## Performance Metrics

### Path Length
- Total Euclidean distance of the planned path
- **Lower is better**

### Smoothness
- Average turn angle (in degrees) at waypoints
- Calculated as mean of direction changes between consecutive path segments
- **Lower is better** (smoother paths have smaller turn angles)

## File Structure

```
IRRT_IACO_Implementation/
├── main.m                          # Main experiment script
├── IRRT_IACO.m                     # IRRT* + IACO combined algorithm
├── IACO_path_optimization.m        # Improved ACO path refinement
├── IRRT.m                          # Improved RRT* algorithm
├── IRRT_ACO.m                      # IRRT* + standard ACO
├── RRT_star.m                      # Standard RRT* (baseline)
├── generate_sparse_map.m           # Generate sparse test maps
├── calculate_path_length.m         # Metrics calculation functions
└── README.md                       # This file
```

## Running the Experiments

### Run all experiments:
```matlab
main.m
```

### Run individual algorithms:
```matlab
% Generate maps
sparse_map = generate_sparse_map(50, 35);
dense_map = generate_dense_map(50, 35);

% Parameters
params.n = 1000;
params.step = 3;
params.s = 6;
params.d = 6;
params.num_ants = 20;
params.Nmax = 50;
params.alpha = 1;
params.beta = 3;
params.rho = 0.1;

% Run IRRT*+IACO
[path, tree] = IRRT_IACO(dense_map, [4, 6], [44, 22], params);

% Calculate metrics
path_length = calculate_path_length(path);
smoothness = calculate_smoothness(path);
```

## Output Files

After running the experiments, the following files are generated:

1. **experiment_results.fig** - MATLAB figure file with all plots
2. **experiment_results.png** - High-resolution PNG of all plots
3. **experiment_results.mat** - MATLAB data file with all results
   - `sparse_results` - Results on sparse maps
   - `dense_results` - Results on dense maps
   - `rrt_results` - RRT* comparison results
   - `irrt_results` - IRRT* comparison results
   - `irrt_aco_results` - IRRT*+ACO comparison results
   - `irrt_iaco_results` - IRRT*+IACO comparison results
   - `params` - Algorithm parameters used

## Key Implementation Details

### Collision Detection
- Uses Bresenham line algorithm for discrete collision checking
- Checks each point along path segment against occupancy grid

### IRRT* Improvements
- Informed sampling toward goal region
- Dynamic step size adjustment
- Optimal parent selection within reconnection radius
- Rewiring mechanism for tree optimization

### IACO Improvements
- Path discretization and waypoint generation
- Adaptive pheromone update based on path quality
- Combination of pheromone and heuristic information
- Path smoothing via line shortcuts

### Path Smoothing
- Iterative shortcutting removes unnecessary waypoints
- Maintains collision-free property
- Improves path smoothness without increasing length significantly

## Expected Results

Based on the paper:

### Experiment 1 (IRRT*+IACO vs PQ-RRT*)
- IRRT*+IACO shows **better path length** and **significantly better smoothness**
- Advantage more pronounced in dense maps
- Consistent performance across different start/goal pairs

### Experiment 2 (Algorithm Comparison)
- **RRT***: Baseline performance
- **IRRT***: Improved path length and smoothness over RRT*
- **IRRT*+ACO**: Significant smoothness improvement over IRRT*
- **IRRT*+IACO**: Best overall, especially in smoothness metric
- Low result fluctuation indicates superior stability

## References

Su, et al. "Dynamic Path Planning for Mobile Robots Based on Improved RRT* and DWA Algorithms," 
*IEEE Transactions on Industrial Electronics*, Vol. 72, No. 10, October 2025.

## Notes

- All distances are in grid units
- Angles are in degrees
- The implementation uses MATLAB's built-in PDist2 for distance calculations
- Collision-free paths are guaranteed if they exist within the configuration space

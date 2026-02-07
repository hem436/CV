# Stop
```
docker stop graph-viz-app
```

# Start again
```
docker start graph-viz-app
```

# Rebuild after code changes
```
docker stop graph-viz-app && docker rm graph-viz-app
docker build -t graph-viz-app .
docker run -d --name graph-viz-app -p 8090:80 graph-viz-app
```

# View logs
```
docker logs graph-viz-app
```

import { useMemo, useState } from 'react'
import './App.css'

type NodeId = string

type GraphNode = {
  id: NodeId
  label: string
  type: 'variable' | 'operation'
  value?: string
  expression?: string
}

type GraphEdge = {
  from: NodeId
  to: NodeId
}

type Graph = {
  nodes: GraphNode[]
  edges: GraphEdge[]
}

type PositionedNode = {
  node: GraphNode
  x: number
  y: number
}

type LaidOutGraph = {
  width: number
  height: number
  positionedNodes: PositionedNode[]
}

type ValueMap = Map<NodeId, number>

const DEFAULT_EQUATIONS = `z = x + y
y = 2 * w
x = sin(w)
w = 3`

function parseEquations(text: string): Graph {
  const nodesMap = new Map<NodeId, GraphNode>()
  const edges: GraphEdge[] = []

  const ensureNode = (id: NodeId, partial?: Partial<GraphNode>): GraphNode => {
    const existing = nodesMap.get(id)
    if (existing) {
      const updated = { ...existing, ...partial }
      nodesMap.set(id, updated)
      return updated
    }
    const created: GraphNode = {
      id,
      label: id,
      type: 'variable',
      ...partial,
    }
    nodesMap.set(id, created)
    return created
  }

  const lines = text
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l.length > 0 && !l.startsWith('#'))

  for (const line of lines) {
    const eqParts = line.split('=')
    if (eqParts.length !== 2) continue

    const left = eqParts[0]?.trim()
    const right = eqParts[1]?.trim()
    if (!left || !right) continue

    const targetNode = ensureNode(left, {
      type: 'variable',
      expression: right,
    })

    const tokens = right.split(/[^a-zA-Z0-9_]+/).filter((t) => t.length > 0)
    for (const token of tokens) {
      // Heuristic: treat lowercase single letters or known variable-like tokens as variables
      const isLikelyVariable =
        /^[a-zA-Z_][a-zA-Z0-9_]*$/.test(token) &&
        !['sin', 'cos', 'tan', 'exp', 'log', 'sqrt', 'pow'].includes(token)

      if (!isLikelyVariable) continue

      const sourceNode = ensureNode(token, { type: 'variable' })
      edges.push({ from: sourceNode.id, to: targetNode.id })
    }
  }

  return {
    nodes: Array.from(nodesMap.values()),
    edges,
  }
}

function layoutGraph(graph: Graph): LaidOutGraph {
  if (graph.nodes.length === 0) {
    return { width: 400, height: 200, positionedNodes: [] }
  }

  // Topological layering based on dependencies
  const inDegree = new Map<NodeId, number>()
  const outgoing = new Map<NodeId, NodeId[]>()
  for (const node of graph.nodes) {
    inDegree.set(node.id, 0)
    outgoing.set(node.id, [])
  }
  for (const edge of graph.edges) {
    inDegree.set(edge.to, (inDegree.get(edge.to) ?? 0) + 1)
    outgoing.get(edge.from)?.push(edge.to)
  }

  const depth = new Map<NodeId, number>()
  const queue: NodeId[] = []

  for (const [id, deg] of inDegree.entries()) {
    if (deg === 0) {
      depth.set(id, 0)
      queue.push(id)
    }
  }

  while (queue.length > 0) {
    const current = queue.shift()!
    const currentDepth = depth.get(current) ?? 0
    for (const next of outgoing.get(current) ?? []) {
      const nextDepth = Math.max(currentDepth + 1, depth.get(next) ?? 0)
      depth.set(next, nextDepth)
      inDegree.set(next, (inDegree.get(next) ?? 1) - 1)
      if ((inDegree.get(next) ?? 0) === 0) {
        queue.push(next)
      }
    }
  }

  // Any nodes not reached get depth 0
  for (const node of graph.nodes) {
    if (!depth.has(node.id)) depth.set(node.id, 0)
  }

  const layers = new Map<number, GraphNode[]>()
  let maxLayer = 0
  for (const node of graph.nodes) {
    const d = depth.get(node.id) ?? 0
    maxLayer = Math.max(maxLayer, d)
    if (!layers.has(d)) layers.set(d, [])
    layers.get(d)!.push(node)
  }

  const paddingX = 60
  const paddingY = 60
  const layerGapY = 160
  const nodeGapX = 200

  let maxLayerWidth = 0
  for (const [, nodes] of layers.entries()) {
    maxLayerWidth = Math.max(maxLayerWidth, nodes.length)
  }

  const width = Math.max(400, paddingX * 2 + Math.max(0, maxLayerWidth - 1) * nodeGapX)
  const height = Math.max(200, paddingY * 2 + maxLayer * layerGapY)

  const positionedNodes: PositionedNode[] = []
  for (const [layerIndex, nodes] of layers.entries()) {
    const totalWidth = (nodes.length - 1) * nodeGapX
    const startX = paddingX + (width - 2 * paddingX - totalWidth) / 2
    const y = paddingY + layerIndex * layerGapY
    nodes.forEach((node, idx) => {
      const x = startX + idx * nodeGapX
      positionedNodes.push({ node, x, y })
    })
  }

  return { width, height, positionedNodes }
}

type LocalGradientMap = Map<string, number>

const EDGE_KEY_SEPARATOR = '->'

function makeEdgeKey(from: NodeId, to: NodeId): string {
  return `${from}${EDGE_KEY_SEPARATOR}${to}`
}

function computeGlobalGradients(
  graph: Graph,
  outputId: NodeId | null,
  localGradients: LocalGradientMap,
): Map<NodeId, number> {
  const result = new Map<NodeId, number>()
  if (!outputId || graph.nodes.length === 0) return result

  // Topological order (forward)
  const inDegree = new Map<NodeId, number>()
  for (const node of graph.nodes) {
    inDegree.set(node.id, 0)
  }
  for (const edge of graph.edges) {
    inDegree.set(edge.to, (inDegree.get(edge.to) ?? 0) + 1)
  }

  const queue: NodeId[] = []
  for (const [id, deg] of inDegree.entries()) {
    if (deg === 0) queue.push(id)
  }

  const order: NodeId[] = []
  while (queue.length > 0) {
    const current = queue.shift()!
    order.push(current)
    for (const edge of graph.edges) {
      if (edge.from !== current) continue
      const next = edge.to
      inDegree.set(next, (inDegree.get(next) ?? 1) - 1)
      if ((inDegree.get(next) ?? 0) === 0) {
        queue.push(next)
      }
    }
  }

  // Reverse-mode accumulation
  result.set(outputId, 1)
  for (let i = order.length - 1; i >= 0; i -= 1) {
    const v = order[i]
    const gradV = result.get(v)
    if (gradV === undefined) continue
    for (const edge of graph.edges) {
      if (edge.to !== v) continue
      const local = localGradients.get(makeEdgeKey(edge.from, edge.to))
      if (local === undefined) continue
      const prev = result.get(edge.from) ?? 0
      result.set(edge.from, prev + gradV * local)
    }
  }

  return result
}

function evaluateNodeValues(graph: Graph): ValueMap {
  const values: ValueMap = new Map()
  if (graph.nodes.length === 0) return values

  // Topological order (same approach as in computeGlobalGradients)
  const inDegree = new Map<NodeId, number>()
  for (const node of graph.nodes) {
    inDegree.set(node.id, 0)
  }
  for (const edge of graph.edges) {
    inDegree.set(edge.to, (inDegree.get(edge.to) ?? 0) + 1)
  }

  const queue: NodeId[] = []
  for (const [id, deg] of inDegree.entries()) {
    if (deg === 0) queue.push(id)
  }

  const order: NodeId[] = []
  while (queue.length > 0) {
    const current = queue.shift()!
    order.push(current)
    for (const edge of graph.edges) {
      if (edge.from !== current) continue
      const next = edge.to
      inDegree.set(next, (inDegree.get(next) ?? 1) - 1)
      if ((inDegree.get(next) ?? 0) === 0) {
        queue.push(next)
      }
    }
  }

  const functionNames = ['sin', 'cos', 'tan', 'exp', 'log', 'sqrt', 'pow']

  for (const nodeId of order) {
    const node = graph.nodes.find((n) => n.id === nodeId)
    if (!node || !node.expression) continue

    try {
      let jsExpr = node.expression
      // Map math-like functions to Math.*
      jsExpr = jsExpr.replace(/\b(sin|cos|tan|exp|log|sqrt|pow)\b/g, (_, fn: string) => `Math.${fn}`)
      // Support ** operator (already valid JS)

      const varMatches = node.expression.match(/[a-zA-Z_][a-zA-Z0-9_]*/g) ?? []
      const varNames = Array.from(
        new Set(varMatches.filter((name) => !functionNames.includes(name))),
      )

      const argValues = varNames.map((name) => values.get(name) ?? 0)

      const fn = new Function(
        ...varNames,
        `return ${jsExpr};`,
      ) as (...args: number[]) => number

      const value = fn(...argValues)
      if (typeof value === 'number' && Number.isFinite(value)) {
        values.set(nodeId, value)
      }
    } catch {
      // Ignore evaluation errors; value remains undefined.
    }
  }

  return values
}

function computeLocalGradients(graph: Graph, values: ValueMap): LocalGradientMap {
  const local: LocalGradientMap = new Map()
  if (graph.nodes.length === 0) return local

  const functionNames = ['sin', 'cos', 'tan', 'exp', 'log', 'sqrt', 'pow']

  /** Compute derivative of a single function call w.r.t. its variable argument */
  function funcDerivative(fnName: string, varName: string, args: string[]): number {
    const x = values.get(varName) ?? 0
    switch (fnName) {
      case 'sin': return Math.cos(x)
      case 'cos': return -Math.sin(x)
      case 'exp': return Math.exp(x)
      case 'log': return x !== 0 ? 1 / x : 0
      case 'sqrt': return x > 0 ? 1 / (2 * Math.sqrt(x)) : 0
      case 'tan': { const t = Math.tan(x); return 1 + t * t }
      case 'pow': {
        // pow(var, n) → n * var^(n-1)
        const n = Number(args[1] ?? 0)
        return n * Math.pow(x, n - 1)
      }
      default: return 0
    }
  }

  for (const node of graph.nodes) {
    const expr = node.expression
    if (!expr) continue

    const right = expr.replace(/\s+/g, '')

    // Split into additive terms (respecting parentheses)
    const terms: string[] = []
    let depth = 0
    let current = ''
    for (let i = 0; i < right.length; i++) {
      const ch = right[i]
      if (ch === '(') depth++
      if (ch === ')') depth--
      if (depth === 0 && (ch === '+' || ch === '-') && i > 0) {
        terms.push(current)
        current = ch === '-' ? '-' : ''
      } else {
        current += ch
      }
    }
    if (current) terms.push(current)

    const gradAccum = new Map<string, number>()

    for (const term of terms) {
      // Try: optional_coef * func(var, args...)
      // e.g. "2*sin(w)", "-3*pow(x,2)", "sin(w)", "-pow(x,3)"
      const coefFuncMatch = term.match(
        /^([+-]?\d*\.?\d*)\*?(sin|cos|tan|exp|log|sqrt|pow)\(([^)]+)\)$/
      )
      if (coefFuncMatch) {
        const [, coefStr, fnName, argsStr] = coefFuncMatch
        const coef = (!coefStr || coefStr === '+') ? 1
          : coefStr === '-' ? -1
          : Number(coefStr)
        if (Number.isNaN(coef)) continue
        const args = argsStr.split(',').map(s => s.trim())
        const varArg = args[0]
        if (varArg && /^[a-zA-Z_][a-zA-Z0-9_]*$/.test(varArg) && !functionNames.includes(varArg)) {
          const d = funcDerivative(fnName, varArg, args)
          gradAccum.set(varArg, (gradAccum.get(varArg) ?? 0) + coef * d)
        }
        continue
      }

      // Try: optional_coef * var ** n
      // e.g. "2*x**3", "x**2", "-x**4"
      const coefStarStarMatch = term.match(
        /^([+-]?\d*\.?\d*)\*?([a-zA-Z_][a-zA-Z0-9_]*)\*\*(\d+\.?\d*)$/
      )
      if (coefStarStarMatch) {
        const [, coefStr, varName, expStr] = coefStarStarMatch
        if (!functionNames.includes(varName)) {
          const coef = (!coefStr || coefStr === '+') ? 1
            : coefStr === '-' ? -1
            : Number(coefStr)
          if (Number.isNaN(coef)) continue
          const n = Number(expStr)
          const x = values.get(varName) ?? 0
          const d = n * Math.pow(x, n - 1)
          gradAccum.set(varName, (gradAccum.get(varName) ?? 0) + coef * d)
        }
        continue
      }

      // Try: coef * var  e.g. "2*w", "-3*x"
      const coefVarMatch = term.match(/^([+-]?\d*\.?\d*)\*([a-zA-Z_][a-zA-Z0-9_]*)$/)
      if (coefVarMatch) {
        const [, coefStr, varName] = coefVarMatch
        if (functionNames.includes(varName)) continue
        const numericCoef =
          coefStr === '' || coefStr === '+' || coefStr === '-' ? (coefStr === '-' ? -1 : 1) : Number(coefStr)
        if (!Number.isNaN(numericCoef)) {
          gradAccum.set(varName, (gradAccum.get(varName) ?? 0) + numericCoef)
        }
        continue
      }

      // Try: bare variable with optional sign, e.g. "a", "+b", "-c"
      const bareVarMatch = term.match(/^([+-]?)([a-zA-Z_][a-zA-Z0-9_]*)$/)
      if (bareVarMatch) {
        const [, sign, varName] = bareVarMatch
        if (functionNames.includes(varName)) continue
        const numericCoef = sign === '-' ? -1 : 1
        gradAccum.set(varName, (gradAccum.get(varName) ?? 0) + numericCoef)
      }
    }

    for (const [varName, grad] of gradAccum.entries()) {
      local.set(makeEdgeKey(varName, node.id), grad)
    }
  }

  return local
}

function App() {
  const [equations, setEquations] = useState(DEFAULT_EQUATIONS)
  const [selectedNodeId, setSelectedNodeId] = useState<NodeId | null>(null)
  const [zoom, setZoom] = useState(1.0)
  const [pan, setPan] = useState({ x: 0, y: 0 })
  const [isDragging, setIsDragging] = useState(false)
  const [dragStart, setDragStart] = useState({ x: 0, y: 0 })
  const [showHelp, setShowHelp] = useState(false)

  const graph = useMemo(() => parseEquations(equations), [equations])
  const defaultOutputId = useMemo(() => {
    if (graph.nodes.length === 0) return null
    const outDegree = new Map<NodeId, number>()
    for (const node of graph.nodes) {
      outDegree.set(node.id, 0)
    }
    for (const edge of graph.edges) {
      outDegree.set(edge.from, (outDegree.get(edge.from) ?? 0) + 1)
    }
    const sinks = graph.nodes.filter((n) => (outDegree.get(n.id) ?? 0) === 0)
    return (sinks[0]?.id ?? graph.nodes[graph.nodes.length - 1]?.id) ?? null
  }, [graph])

  // Use the sink node as the global output (e.g. z) so gradients are always d(output)/d(parameter)
  const outputNodeId = defaultOutputId
  const nodeValues = useMemo(() => evaluateNodeValues(graph), [graph])
  const localGradients = useMemo(
    () => computeLocalGradients(graph, nodeValues),
    [graph, nodeValues],
  )
  const globalGradients = useMemo(
    () => computeGlobalGradients(graph, outputNodeId, localGradients),
    [graph, outputNodeId, localGradients],
  )
  const laidOut = useMemo(() => layoutGraph(graph), [graph])
  const selectedNode = useMemo(
    () => graph.nodes.find((n) => n.id === selectedNodeId) ?? null,
    [graph.nodes, selectedNodeId]
  )

  const incomingEdges = useMemo(
    () => graph.edges.filter((e) => e.to === selectedNodeId),
    [graph.edges, selectedNodeId],
  )
  const outgoingEdges = useMemo(
    () => graph.edges.filter((e) => e.from === selectedNodeId),
    [graph.edges, selectedNodeId],
  )

  const handleZoomIn = () => {
    setZoom((prevZoom) => {
      const newZoom = Math.min(prevZoom * 1.2, 5)
      const oldVBW = laidOut.width / prevZoom
      const oldVBH = laidOut.height / prevZoom
      const newVBW = laidOut.width / newZoom
      const newVBH = laidOut.height / newZoom
      setPan((prev) => ({
        x: prev.x + (oldVBW - newVBW) / 2,
        y: prev.y + (oldVBH - newVBH) / 2,
      }))
      return newZoom
    })
  }

  const handleZoomOut = () => {
    setZoom((prevZoom) => {
      const newZoom = Math.max(prevZoom / 1.2, 0.2)
      const oldVBW = laidOut.width / prevZoom
      const oldVBH = laidOut.height / prevZoom
      const newVBW = laidOut.width / newZoom
      const newVBH = laidOut.height / newZoom
      setPan((prev) => ({
        x: prev.x + (oldVBW - newVBW) / 2,
        y: prev.y + (oldVBH - newVBH) / 2,
      }))
      return newZoom
    })
  }

  const handleWheel = (e: React.WheelEvent<SVGSVGElement>) => {
    e.preventDefault()
    const svg = e.currentTarget
    const rect = svg.getBoundingClientRect()
    const mx = e.clientX - rect.left
    const my = e.clientY - rect.top
    const vbW = laidOut.width / zoom
    const vbH = laidOut.height / zoom
    const mouseVBX = pan.x + (mx / rect.width) * vbW
    const mouseVBY = pan.y + (my / rect.height) * vbH

    const factor = e.deltaY < 0 ? 1.1 : 1 / 1.1
    const newZoom = Math.min(Math.max(zoom * factor, 0.2), 5)

    const newVBW = laidOut.width / newZoom
    const newVBH = laidOut.height / newZoom
    const newPanX = mouseVBX - (mx / rect.width) * newVBW
    const newPanY = mouseVBY - (my / rect.height) * newVBH

    setZoom(newZoom)
    setPan({ x: newPanX, y: newPanY })
  }

  const handleMouseDown = (e: React.MouseEvent<SVGSVGElement>) => {
    if (e.button !== 0) return
    setIsDragging(true)
    setDragStart({ x: e.clientX, y: e.clientY })
  }

  const handleMouseMove = (e: React.MouseEvent<SVGSVGElement>) => {
    if (!isDragging) return
    const svg = e.currentTarget
    const rect = svg.getBoundingClientRect()
    const vbW = laidOut.width / zoom
    const vbH = laidOut.height / zoom
    const dx = ((e.clientX - dragStart.x) / rect.width) * vbW
    const dy = ((e.clientY - dragStart.y) / rect.height) * vbH
    setPan((prev) => ({ x: prev.x - dx, y: prev.y - dy }))
    setDragStart({ x: e.clientX, y: e.clientY })
  }

  const handleMouseUp = () => {
    setIsDragging(false)
  }

  const handleMouseLeave = () => {
    setIsDragging(false)
  }

  return (
    <div className="app-root">
      <header className="app-header">
        <h1>Computation Graph Explorer</h1>
        <p className="subtitle">
          Paste equations, visualize dependencies, and inspect node attributes.
        </p>
      </header>

      {/* Equations section - full width on top */}
      <section className="panel panel-equations">
        <div className="panel-header-row">
          <h2>Equations</h2>
          <button
            className="help-btn"
            onClick={() => setShowHelp(true)}
            title="Supported operations"
            aria-label="Help"
          >
            ?
          </button>
        </div>
        <textarea
          className="equations-input"
          value={equations}
          onChange={(e) => setEquations(e.target.value)}
          spellCheck={false}
        />
        <p className="hint">
          Use one equation per line, like <code>z = x + y</code>. Variable
          dependencies will be inferred automatically.
        </p>
      </section>

      {/* Help Modal */}
      {showHelp && (
        <div className="help-overlay" onClick={() => setShowHelp(false)}>
          <div className="help-modal" onClick={(e) => e.stopPropagation()}>
            <div className="help-modal-header">
              <h2>Supported Operations</h2>
              <button
                className="help-close-btn"
                onClick={() => setShowHelp(false)}
                aria-label="Close"
              >
                ✕
              </button>
            </div>
            <div className="help-modal-body">
              <div className="help-section">
                <h3>Arithmetic</h3>
                <table className="help-table">
                  <thead>
                    <tr><th>Operation</th><th>Syntax</th><th>Example</th></tr>
                  </thead>
                  <tbody>
                    <tr><td>Addition</td><td><code>+</code></td><td><code>z = x + y</code></td></tr>
                    <tr><td>Subtraction</td><td><code>-</code></td><td><code>z = x - y</code></td></tr>
                    <tr><td>Multiplication</td><td><code>*</code></td><td><code>y = 2 * w</code></td></tr>
                    <tr><td>Division</td><td><code>/</code></td><td><code>y = x / 2</code></td></tr>
                    <tr><td>Power</td><td><code>**</code> or <code>pow()</code></td><td><code>y = x ** 2</code> or <code>y = pow(x, 3)</code></td></tr>
                    <tr><td>Parentheses</td><td><code>( )</code></td><td><code>z = (x + y) * 2</code></td></tr>
                  </tbody>
                </table>
              </div>
              <div className="help-section">
                <h3>Functions <span className="help-badge">with auto-gradient</span></h3>
                <table className="help-table">
                  <thead>
                    <tr><th>Function</th><th>Syntax</th><th>Example</th></tr>
                  </thead>
                  <tbody>
                    <tr><td>Sine</td><td><code>sin(x)</code></td><td><code>y = sin(w)</code></td></tr>
                    <tr><td>Cosine</td><td><code>cos(x)</code></td><td><code>y = cos(w)</code></td></tr>
                    <tr><td>Tangent</td><td><code>tan(x)</code></td><td><code>y = tan(w)</code></td></tr>
                    <tr><td>Exponential</td><td><code>exp(x)</code></td><td><code>y = exp(w)</code></td></tr>
                    <tr><td>Natural log</td><td><code>log(x)</code></td><td><code>y = log(w)</code></td></tr>
                    <tr><td>Square root</td><td><code>sqrt(x)</code></td><td><code>y = sqrt(w)</code></td></tr>
                    <tr><td>Power</td><td><code>pow(x, n)</code> or <code>x ** n</code></td><td><code>y = pow(x, 3)</code></td></tr>
                  </tbody>
                </table>
              </div>
              <div className="help-section">
                <h3>Tips</h3>
                <ul className="help-tips">
                  <li>One equation per line: <code>variable = expression</code></li>
                  <li>Lines starting with <code>#</code> are treated as comments</li>
                  <li>Variable dependencies are inferred automatically from the right-hand side</li>
                  <li>Gradients are computed via reverse-mode autodiff from the output node</li>
                  <li>Click any node in the graph to inspect its value and gradient</li>
                </ul>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Graph + Node Details side by side */}
      <main className="app-main">
        <section className="panel panel-center">
          <h2>Graph</h2>
          <div className="graph-canvas">
            {graph.nodes.length === 0 && (
              <div className="empty-state">No nodes yet. Add some equations.</div>
            )}
            {graph.nodes.length > 0 && (
              <svg
                className="graph-svg"
                viewBox={`${pan.x} ${pan.y} ${laidOut.width / zoom} ${laidOut.height / zoom}`}
                onWheel={handleWheel}
                onMouseDown={handleMouseDown}
                onMouseMove={handleMouseMove}
                onMouseUp={handleMouseUp}
                onMouseLeave={handleMouseLeave}
                style={{ cursor: isDragging ? 'grabbing' : 'grab' }}
              >
                <defs>
                  <marker
                    id="arrow"
                    viewBox="0 0 10 10"
                    refX="10"
                    refY="5"
                    markerWidth="6"
                    markerHeight="6"
                    orient="auto-start-reverse"
                  >
                    <path d="M 0 0 L 10 5 L 0 10 z" fill="#9ca3af" />
                  </marker>
                </defs>

                {graph.edges.map((edge, idx) => {
                  const from = laidOut.positionedNodes.find(
                    (p) => p.node.id === edge.from
                  )
                  const to = laidOut.positionedNodes.find((p) => p.node.id === edge.to)
                  if (!from || !to) return null
                  const nodeRadiusY = 20
                  const y1 = from.y + (nodeRadiusY)
                  const y2 = to.y - (nodeRadiusY)
                  // Position label at 40% along the edge so labels on converging
                  // edges don't overlap at the midpoint
                  const labelX = from.x + (to.x - from.x) * 0.4
                  const labelY = y1 + (y2 - y1) * 0.4
                  // Offset label perpendicular to the edge so it doesn't sit on the line
                  const edgeDx = to.x - from.x
                  const edgeDy = y2 - y1
                  const edgeLen = Math.sqrt(edgeDx * edgeDx + edgeDy * edgeDy) || 1
                  const perpX = -edgeDy / edgeLen * 10
                  const perpY = edgeDx / edgeLen * 10
                  return (
                    <g key={`${edge.from}-${edge.to}-${idx}`}>
                      <line
                        x1={from.x}
                        y1={y1}
                        x2={to.x}
                        y2={y2}
                        stroke="#9ca3af"
                        strokeWidth={1.5}
                        markerEnd="url(#arrow)"
                      />
                      {localGradients.has(makeEdgeKey(edge.from, edge.to)) && (
                        <text
                          x={labelX + perpX}
                          y={labelY + perpY}
                          textAnchor="middle"
                          className="edge-gradient-label"
                        >
                          ∂{to.node.id}/∂{from.node.id} ={' '}
                          {localGradients.get(makeEdgeKey(edge.from, edge.to))?.toFixed(2)}
                        </text>
                      )}
                    </g>
                  )
                })}

                {laidOut.positionedNodes.map(({ node, x, y }) => {
                  const isSelected = node.id === selectedNodeId
                  const radiusX = 40
                  const radiusY = 20
                  const transform = `translate(${x}, ${y})`

                  return (
                    <g
                      key={node.id}
                      transform={transform}
                      className="graph-node-group"
                      onClick={() =>
                        setSelectedNodeId((prev) => (prev === node.id ? null : node.id))
                      }
                    >
                      <ellipse
                        rx={radiusX}
                        ry={radiusY}
                        className={
                          'graph-node-ellipse' +
                          (isSelected ? ' graph-node-ellipse-selected' : '')
                        }
                      />
                      <text
                        textAnchor="middle"
                        alignmentBaseline="middle"
                        className="graph-node-text"
                      >
                        {node.id}
                      </text>
                    </g>
                  )
                })}
              </svg>
            )}{/* Graph Zoom Control */}
            <div className="zoom-controls">
              <button onClick={handleZoomIn} title="Zoom In">+</button>
              <button onClick={handleZoomOut} title="Zoom Out">−</button>
            </div>
          </div>
        </section>

        <section className="panel panel-right">
          <h2>Node Details</h2>
          {!selectedNode && <p>Select a node to view its attributes.</p>}
          {selectedNode && (
            <div className="node-details">
              <div className="detail-row">
                <span className="detail-label">ID</span>
                <span className="detail-value">{selectedNode.id}</span>
              </div>
              {nodeValues.has(selectedNode.id) && (
                <div className="detail-row">
                  <span className="detail-label">Value</span>
                  <span className="detail-value code">
                    {selectedNode.id} = {nodeValues.get(selectedNode.id)?.toFixed(4)}
                  </span>
                </div>
              )}
              {outputNodeId && globalGradients.has(selectedNode.id) && (
                <div className="detail-row">
                  <span className="detail-label">
                    Global gradient (parameters / weights)
                  </span>
                  <span className="detail-value code">
                    ∂{outputNodeId}/∂{selectedNode.id} ={' '}
                    {globalGradients.get(selectedNode.id)?.toFixed(4)}
                  </span>
                </div>
              )}
              <div className="detail-row">
                <span className="detail-label">Type</span>
                <span className="detail-value">{selectedNode.type}</span>
              </div>
              {selectedNode.expression && (
                <div className="detail-row">
                  <span className="detail-label">Expression</span>
                  <span className="detail-value code">
                    {selectedNode.id} = {selectedNode.expression}
                  </span>
                </div>
              )}
              {incomingEdges.length > 0 && (
                <div className="detail-row">
                  <span className="detail-label">Inputs</span>
                  <span className="detail-value">
                    {incomingEdges
                      .map((e) => graph.nodes.find((n) => n.id === e.from)?.label ?? e.from)
                      .join(', ')}
                  </span>
                </div>
              )}
              {outgoingEdges.length > 0 && (
                <div className="detail-row">
                  <span className="detail-label">Consumers</span>
                  <span className="detail-value">
                    {outgoingEdges
                      .map((e) => graph.nodes.find((n) => n.id === e.to)?.label ?? e.to)
                      .join(', ')}
                  </span>
                </div>
              )}
            </div>
          )}
        </section>
      </main>
    </div>
  )
}

export default App

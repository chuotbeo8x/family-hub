/**
 * Genealogy Graph Engine
 * Handles relationship validation (cycle detection), Patrilineal hierarchy,
 * and Ego-Centric 360 kinship network exploration.
 */

export type RelationType = 'PARENT_CHILD' | 'SPOUSE';

export interface Edge {
  from: string; // Parent or Spouse 1
  to: string; // Child or Spouse 2
  type: RelationType;
}

export interface GraphValidationResult {
  valid: boolean;
  error?: string;
}

export interface EgoNetworkNode {
  profileId: string;
  distance: number;
  relationPath: string[];
}

export interface TreeNode {
  id: string;
  children: TreeNode[];
}

/**
 * Validates that adding a new edge does not introduce a parent-child cycle.
 * For PARENT_CHILD edges (from = parent, to = child), a cycle is created if there is
 * already a directed path from `to` to `from` in the parent-child graph.
 */
export function validateNoCycle(existingEdges: Edge[], newEdge: Edge): GraphValidationResult {
  if (newEdge.type !== 'PARENT_CHILD') {
    return { valid: true };
  }

  if (newEdge.from === newEdge.to) {
    return { valid: false, error: 'CYCLIC_RELATIONSHIP_ERROR' };
  }

  // Build adjacency list for existing directed PARENT_CHILD edges
  const adj = new Map<string, string[]>();
  for (const edge of existingEdges) {
    if (edge.type === 'PARENT_CHILD') {
      const neighbors = adj.get(edge.from) || [];
      neighbors.push(edge.to);
      adj.set(edge.from, neighbors);
    }
  }

  // Check if a path already exists from newEdge.to to newEdge.from (which would close a cycle)
  const visited = new Set<string>();
  const queue: string[] = [newEdge.to];
  visited.add(newEdge.to);

  while (queue.length > 0) {
    const current = queue.shift()!;
    if (current === newEdge.from) {
      return { valid: false, error: 'CYCLIC_RELATIONSHIP_ERROR' };
    }

    const children = adj.get(current) || [];
    for (const child of children) {
      if (!visited.has(child)) {
        visited.add(child);
        queue.push(child);
      }
    }
  }

  return { valid: true };
}

/**
 * Builds a hierarchical Patrilineal tree starting from root patriarch.
 */
export function buildPatrilinealTree(rootProfileId: string, edges: Edge[]): TreeNode {
  const childrenMap = new Map<string, string[]>();
  for (const edge of edges) {
    if (edge.type === 'PARENT_CHILD') {
      const list = childrenMap.get(edge.from) || [];
      list.push(edge.to);
      childrenMap.set(edge.from, list);
    }
  }

  function createSubtree(id: string): TreeNode {
    const childrenIds = childrenMap.get(id) || [];
    return {
      id,
      children: childrenIds.map((childId) => createSubtree(childId)),
    };
  }

  return createSubtree(rootProfileId);
}

/**
 * Builds an Ego-Centric 360° kinship network from userProfileId using Breadth-First Search (BFS)
 * up to maxDepth. Traverses kinship both ways (parent-child, child-parent, spouse-spouse).
 */
export function buildEgoCentricNetwork(
  userProfileId: string,
  edges: Edge[],
  maxDepth: number = 2
): EgoNetworkNode[] {
  // Build undirected adjacency graph with relation metadata
  interface Neighbor {
    id: string;
    label: string;
  }
  const adj = new Map<string, Neighbor[]>();

  function addNeighbor(u: string, v: string, label: string) {
    const list = adj.get(u) || [];
    list.push({ id: v, label });
    adj.set(u, list);
  }

  for (const edge of edges) {
    if (edge.type === 'PARENT_CHILD') {
      addNeighbor(edge.from, edge.to, 'CHILD');
      addNeighbor(edge.to, edge.from, 'PARENT');
    } else if (edge.type === 'SPOUSE') {
      addNeighbor(edge.from, edge.to, 'SPOUSE');
      addNeighbor(edge.to, edge.from, 'SPOUSE');
    }
  }

  const result: EgoNetworkNode[] = [];
  const visited = new Set<string>([userProfileId]);
  const queue: { id: string; distance: number; path: string[] }[] = [
    { id: userProfileId, distance: 0, path: [] },
  ];

  while (queue.length > 0) {
    const current = queue.shift()!;
    if (current.distance > 0) {
      result.push({
        profileId: current.id,
        distance: current.distance,
        relationPath: current.path,
      });
    }

    if (current.distance < maxDepth) {
      const neighbors = adj.get(current.id) || [];
      for (const neighbor of neighbors) {
        if (!visited.has(neighbor.id)) {
          visited.add(neighbor.id);
          queue.push({
            id: neighbor.id,
            distance: current.distance + 1,
            path: [...current.path, neighbor.label],
          });
        }
      }
    }
  }

  return result;
}

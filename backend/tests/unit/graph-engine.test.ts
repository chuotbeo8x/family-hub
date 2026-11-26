import {
  validateNoCycle,
  buildPatrilinealTree,
  buildEgoCentricNetwork,
  Edge,
} from '../../src/services/graph-engine';

describe('Genealogy Graph Engine', () => {
  it('detects and rejects parent-child cycles (A -> B -> C -> A)', () => {
    const existingEdges: Edge[] = [
      { from: 'A', to: 'B', type: 'PARENT_CHILD' },
      { from: 'B', to: 'C', type: 'PARENT_CHILD' },
    ];
    const invalidEdge: Edge = { from: 'C', to: 'A', type: 'PARENT_CHILD' };
    const result = validateNoCycle(existingEdges, invalidEdge);
    expect(result.valid).toBe(false);
    expect(result.error).toBe('CYCLIC_RELATIONSHIP_ERROR');
  });

  it('allows valid acyclic parent-child relationships', () => {
    const existingEdges: Edge[] = [
      { from: 'Grandfather', to: 'Father', type: 'PARENT_CHILD' },
      { from: 'Father', to: 'Child', type: 'PARENT_CHILD' },
    ];
    const validEdge: Edge = { from: 'Father', to: 'SecondChild', type: 'PARENT_CHILD' };
    const result = validateNoCycle(existingEdges, validEdge);
    expect(result.valid).toBe(true);
    expect(result.error).toBeUndefined();
  });

  it('traverses ego-centric network up to depth 2 (includes spouse and in-laws)', () => {
    const edges: Edge[] = [
      { from: 'Me', to: 'Spouse', type: 'SPOUSE' },
      { from: 'FatherInLaw', to: 'Spouse', type: 'PARENT_CHILD' },
      { from: 'MyFather', to: 'Me', type: 'PARENT_CHILD' },
      { from: 'Me', to: 'MyChild', type: 'PARENT_CHILD' },
    ];
    const network = buildEgoCentricNetwork('Me', edges, 2);
    const profileIds = network.map((n) => n.profileId);
    expect(profileIds).toContain('Spouse');
    expect(profileIds).toContain('FatherInLaw');
    expect(profileIds).toContain('MyFather');
    expect(profileIds).toContain('MyChild');

    const fatherInLawNode = network.find((n) => n.profileId === 'FatherInLaw');
    expect(fatherInLawNode?.distance).toBe(2);
  });

  it('builds a hierarchical patrilineal tree starting from a root patriarch', () => {
    const edges: Edge[] = [
      { from: 'Patriarch', to: 'Son1', type: 'PARENT_CHILD' },
      { from: 'Patriarch', to: 'Son2', type: 'PARENT_CHILD' },
      { from: 'Son1', to: 'Grandson1', type: 'PARENT_CHILD' },
    ];
    const tree = buildPatrilinealTree('Patriarch', edges);
    expect(tree.id).toBe('Patriarch');
    expect(tree.children).toHaveLength(2);
    expect(tree.children[0].id).toBe('Son1');
    expect(tree.children[0].children).toHaveLength(1);
    expect(tree.children[0].children[0].id).toBe('Grandson1');
  });
});

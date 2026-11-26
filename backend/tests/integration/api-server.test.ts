import { createServer, Server } from 'http';
import { appHandler } from '../../src/app';

describe('Backend REST API Server Integration', () => {
  let server: Server;
  let baseUrl: string;

  beforeAll((done) => {
    server = createServer(appHandler);
    server.listen(0, () => {
      const addr = server.address();
      if (addr && typeof addr === 'object') {
        baseUrl = `http://localhost:${addr.port}`;
      }
      done();
    });
  });

  afterAll((done) => {
    server.close(done);
  });

  it('GET /health returns 200 OK with server status', async () => {
    const res = await fetch(`${baseUrl}/health`);
    const json = (await res.json()) as any;
    expect(res.status).toBe(200);
    expect(json.status).toBe('ok');
    expect(json.service).toBe('family-hub-backend');
  });

  it('POST /api/calendar/death-anniversary computes correct solar date', async () => {
    const res = await fetch(`${baseUrl}/api/calendar/death-anniversary`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        lunarDay: 15,
        lunarMonth: 8,
        isLeap: false,
        targetSolarYear: 2026,
      }),
    });
    const json = (await res.json()) as any;
    expect(res.status).toBe(200);
    expect(json.year).toBe(2026);
    expect(json.month).toBe(9);
    expect(json.day).toBe(25);
  });

  it('POST /api/genealogy/validate-edge rejects cyclic relationships', async () => {
    const res = await fetch(`${baseUrl}/api/genealogy/validate-edge`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        existingEdges: [
          { from: 'A', to: 'B', type: 'PARENT_CHILD' },
          { from: 'B', to: 'C', type: 'PARENT_CHILD' },
        ],
        newEdge: { from: 'C', to: 'A', type: 'PARENT_CHILD' },
      }),
    });
    const json = (await res.json()) as any;
    expect(res.status).toBe(400);
    expect(json.valid).toBe(false);
    expect(json.error).toBe('CYCLIC_RELATIONSHIP_ERROR');
  });

  it('POST /api/webhooks/telegram parses Vietnamese shorthand expense into common family fund', async () => {
    const res = await fetch(`${baseUrl}/api/webhooks/telegram`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        message: { text: 'mua sua cho con 250k quy chung' },
      }),
    });
    const json = (await res.json()) as any;
    expect(res.status).toBe(200);
    expect(json.success).toBe(true);
    expect(json.parsed.amount).toBe(250000);
    expect(json.parsed.isFamily).toBe(true);
  });
});

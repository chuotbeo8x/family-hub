import { IncomingMessage, ServerResponse } from 'http';
import { solarToLunar, lunarToSolar, getNextDeathAnniversarySolar } from './utils/lunar-calendar';
import { validateNoCycle, buildEgoCentricNetwork, buildPatrilinealTree, Edge } from './services/graph-engine';
import { promoteExpenseToFamily } from './services/sharing-bridge';
import { parseTelegramQuickLog } from './adapters/telegram-bot-adapter';
import {
  findShadowDuplicates,
  mergePersonRecords,
  redeemInvite,
} from './services/identity-service';
import {
  buildDailyDigest,
  extractMessageActionHints,
  summarizeEventRsvp,
} from './services/inbox-service';
import { paginateByCursor } from './utils/pagination';

function sendJson(res: ServerResponse, status: number, data: any) {
  res.writeHead(status, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(data));
}

function parseBody(req: IncomingMessage): Promise<any> {
  return new Promise((resolve, reject) => {
    let body = '';
    req.on('data', (chunk) => (body += chunk));
    req.on('end', () => {
      try {
        resolve(body ? JSON.parse(body) : {});
      } catch (err) {
        reject(err);
      }
    });
    req.on('error', reject);
  });
}

export async function appHandler(req: IncomingMessage, res: ServerResponse) {
  const url = req.url || '';
  const method = req.method || 'GET';

  // Health check
  if (method === 'GET' && url === '/health') {
    return sendJson(res, 200, {
      status: 'ok',
      service: 'family-hub-backend',
      timestamp: new Date().toISOString(),
    });
  }

  // POST /api/calendar/death-anniversary
  if (method === 'POST' && url === '/api/calendar/death-anniversary') {
    try {
      const body = await parseBody(req);
      const { lunarDay, lunarMonth, isLeap, targetSolarYear } = body;
      const solar = getNextDeathAnniversarySolar(
        Number(lunarDay),
        Number(lunarMonth),
        Boolean(isLeap),
        Number(targetSolarYear)
      );
      return sendJson(res, 200, solar);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/genealogy/validate-edge
  if (method === 'POST' && url === '/api/genealogy/validate-edge') {
    try {
      const body = await parseBody(req);
      const { existingEdges, newEdge } = body;
      const result = validateNoCycle(existingEdges || [], newEdge);
      if (!result.valid) {
        return sendJson(res, 400, result);
      }
      return sendJson(res, 200, result);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/expenses/promote
  if (method === 'POST' && url === '/api/expenses/promote') {
    try {
      const body = await parseBody(req);
      const { expense, targetFamilyId } = body;
      const promoted = promoteExpenseToFamily(expense, targetFamilyId);
      return sendJson(res, 200, promoted);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/identity/duplicates
  if (method === 'POST' && url === '/api/identity/duplicates') {
    try {
      const body = await parseBody(req);
      const matches = findShadowDuplicates(body.persons || [], body.candidate || {});
      return sendJson(res, 200, { matches });
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/identity/invites/redeem
  if (method === 'POST' && url === '/api/identity/invites/redeem') {
    try {
      const body = await parseBody(req);
      const result = redeemInvite({
        invite: body.invite,
        persons: body.persons || [],
        requesterAccountId: body.requesterAccountId,
        requesterName: body.requesterName,
        requesterPhone: body.requesterPhone,
        requesterPhoneVerified: Boolean(body.requesterPhoneVerified),
        selectedTargetPersonId: body.selectedTargetPersonId,
      });
      return sendJson(res, result.success ? 200 : 400, result);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/identity/persons/merge
  if (method === 'POST' && url === '/api/identity/persons/merge') {
    try {
      const body = await parseBody(req);
      const result = mergePersonRecords({
        primary: body.primary,
        duplicate: body.duplicate,
        edges: body.edges || [],
      });
      return sendJson(res, 200, result);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/webhooks/telegram
  if (method === 'POST' && url === '/api/webhooks/telegram') {
    try {
      const body = await parseBody(req);
      const text = body.message?.text || '';
      const parsed = parseTelegramQuickLog(text);
      if (!parsed) {
        return sendJson(res, 200, { success: false, message: 'NO_EXPENSE_DETECTED' });
      }
      return sendJson(res, 200, { success: true, parsed });
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/inbox/rsvp/summary
  if (method === 'POST' && url === '/api/inbox/rsvp/summary') {
    try {
      const body = await parseBody(req);
      const summary = summarizeEventRsvp(
        body.eventId || '',
        body.records || [],
        body.seatsPerTable || 6
      );
      return sendJson(res, 200, summary);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/inbox/message-hints
  if (method === 'POST' && url === '/api/inbox/message-hints') {
    try {
      const body = await parseBody(req);
      const hints = extractMessageActionHints(body.text || '');
      return sendJson(res, 200, hints);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/inbox/digest
  if (method === 'POST' && url === '/api/inbox/digest') {
    try {
      const body = await parseBody(req);
      const digest = buildDailyDigest(body.items || [], body.dateLabel);
      return sendJson(res, 200, digest);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  // POST /api/inbox/paginate
  if (method === 'POST' && url === '/api/inbox/paginate') {
    try {
      const body = await parseBody(req);
      const page = paginateByCursor(body.items || [], {
        cursor: body.cursor,
        limit: body.limit,
      });
      return sendJson(res, 200, page);
    } catch (e: any) {
      return sendJson(res, 400, { error: e.message });
    }
  }

  return sendJson(res, 404, { error: 'ROUTE_NOT_FOUND' });
}

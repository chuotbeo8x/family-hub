import * as fs from 'fs';
import * as path from 'path';

describe('PostgreSQL Schema & Row-Level Security (RLS) Migrations', () => {
  const migrationsDir = path.resolve(__dirname, '../../migrations');
  const schemaSql = fs.readFileSync(
    path.join(migrationsDir, '001_initial_schema.sql'),
    'utf-8'
  );
  const rlsSql = fs.readFileSync(
    path.join(migrationsDir, '002_row_level_security.sql'),
    'utf-8'
  );

  it('defines all core domain tables required by the specification', () => {
    const requiredTables = [
      'clans',
      'families',
      'profiles',
      'family_members',
      'relationships',
      'expenses',
      'health_records',
      'emergency_grants',
      'documents',
    ];
    for (const table of requiredTables) {
      expect(schemaSql).toMatch(new RegExp(`CREATE TABLE IF NOT EXISTS\\s+${table}\\b`, 'i'));
    }
  });

  it('prevents self-referencing relationships at the schema constraint level', () => {
    expect(schemaSql).toContain('CHECK (from_profile_id <> to_profile_id)');
  });

  it('enables PostgreSQL Row-Level Security on expenses, health_records, and documents', () => {
    expect(rlsSql).toContain('ALTER TABLE expenses ENABLE ROW LEVEL SECURITY');
    expect(rlsSql).toContain('ALTER TABLE health_records ENABLE ROW LEVEL SECURITY');
    expect(rlsSql).toContain('ALTER TABLE documents ENABLE ROW LEVEL SECURITY');
  });

  it('isolates family expenses and documents strictly by current_profile_id and family_members', () => {
    expect(rlsSql).toContain('CREATE POLICY policy_expenses_select ON expenses');
    expect(rlsSql).toContain('owner_id = current_profile_id()');
    expect(rlsSql).toContain('SELECT family_id FROM family_members WHERE profile_id = current_profile_id()');
    expect(rlsSql).toContain('CREATE POLICY policy_documents_select ON documents');
    // Clan ID must never grant read access to family financial records
    expect(rlsSql).not.toMatch(/clan_id\s+IN/i);
  });

  it('enforces Break-Glass expiration checks on emergency health_records access', () => {
    expect(rlsSql).toContain('CREATE POLICY policy_health_records_select ON health_records');
    expect(rlsSql).toContain('is_emergency_crucial = TRUE');
    expect(rlsSql).toContain('active = TRUE');
    expect(rlsSql).toContain('expires_at >= CURRENT_TIMESTAMP');
  });
});

-- 002_row_level_security.sql
-- Row-Level Security Policies for Family Hub
-- Enforces privacy boundaries: Clan != Family != Personal

-- Helper function to extract current authenticated profile ID from session variable
CREATE OR REPLACE FUNCTION current_profile_id() RETURNS UUID AS $$
BEGIN
    RETURN NULLIF(current_setting('app.current_profile_id', true), '')::UUID;
END;
$$ LANGUAGE plpgsql STABLE;

-- 1. Enable RLS on sensitive tables
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE health_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE documents ENABLE ROW LEVEL SECURITY;

-- 2. Security Policies for Expenses:
-- - A user can see their own personal expenses
-- - A user can see shared expenses belonging to families they are members of
-- - Clang leaders / external clan members CANNOT query family expenses
CREATE POLICY policy_expenses_select ON expenses
    FOR SELECT
    USING (
        owner_id = current_profile_id()
        OR (
            is_shared = TRUE 
            AND family_id IN (
                SELECT family_id FROM family_members WHERE profile_id = current_profile_id()
            )
        )
    );

CREATE POLICY policy_expenses_insert ON expenses
    FOR INSERT
    WITH CHECK (
        owner_id = current_profile_id()
    );

-- 3. Security Policies for Health Records:
-- - Owner can view all their records
-- - Break-Glass Emergency: another user can view ONLY emergency-crucial records
--   if an active, non-expired emergency grant exists.
CREATE POLICY policy_health_records_select ON health_records
    FOR SELECT
    USING (
        profile_id = current_profile_id()
        OR (
            is_emergency_crucial = TRUE
            AND profile_id IN (
                SELECT profile_id FROM emergency_grants 
                WHERE granted_to_profile_id = current_profile_id()
                  AND active = TRUE 
                  AND expires_at >= CURRENT_TIMESTAMP
            )
        )
    );

-- 4. Security Policies for Encrypted Documents:
-- - Owner has full access to their personal vault
-- - Family members have access if document is placed in the family vault
CREATE POLICY policy_documents_select ON documents
    FOR SELECT
    USING (
        owner_id = current_profile_id()
        OR (
            is_family_vault = TRUE 
            AND family_id IN (
                SELECT family_id FROM family_members WHERE profile_id = current_profile_id()
            )
        )
    );

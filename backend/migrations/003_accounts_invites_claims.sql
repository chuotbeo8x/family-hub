-- 003_accounts_invites_claims.sql
-- Separates Auth Accounts from Person Profiles, adds Lifecycle Status,
-- Direct/Group Invites, Senior Companion QR Pairing, Claim Approvals, and Merge Audit Logs.

-- 1. Authenticated Accounts (Phone OTP / Google / Apple / Senior QR)
CREATE TABLE IF NOT EXISTS auth_accounts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    phone_e164 VARCHAR(24) UNIQUE,
    email VARCHAR(255) UNIQUE,
    auth_provider VARCHAR(24) NOT NULL CHECK (auth_provider IN ('PHONE_OTP', 'GOOGLE', 'APPLE', 'LOCAL_GUEST', 'SENIOR_QR')),
    is_verified BOOLEAN DEFAULT FALSE,
    last_login_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 2. Extend profiles (PersonRecord) with Account claim link, Lifecycle, Contact & Burial metadata
ALTER TABLE profiles
    ADD COLUMN IF NOT EXISTS claimed_by_account_id UUID UNIQUE REFERENCES auth_accounts(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS lifecycle_status VARCHAR(20) NOT NULL DEFAULT 'MANAGED'
        CHECK (lifecycle_status IN ('CLAIMED', 'INVITED', 'MANAGED', 'DECEASED')),
    ADD COLUMN IF NOT EXISTS phone_e164 VARCHAR(24),
    ADD COLUMN IF NOT EXISTS province VARCHAR(120),
    ADD COLUMN IF NOT EXISTS burial_place TEXT,
    ADD COLUMN IF NOT EXISTS burial_lat DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS burial_lng DOUBLE PRECISION;

CREATE INDEX IF NOT EXISTS idx_profiles_phone ON profiles(phone_e164);
CREATE INDEX IF NOT EXISTS idx_profiles_claimed_account ON profiles(claimed_by_account_id);

-- 3. Clan Memberships (1-N Multi-Clan access levels distinct from Family memberships)
CREATE TABLE IF NOT EXISTS clan_members (
    clan_id UUID NOT NULL REFERENCES clans(id) ON DELETE CASCADE,
    profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    access_level VARCHAR(20) NOT NULL CHECK (access_level IN ('ADMIN', 'MANAGER', 'MEMBER', 'VIEWER')),
    custom_title VARCHAR(120),
    branch_name VARCHAR(100),
    generation INT,
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (clan_id, profile_id)
);

-- 4. Space Invites (Direct 1-1 claim, Group Clan/Family invite, or Senior Companion QR)
CREATE TABLE IF NOT EXISTS space_invites (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    space_type VARCHAR(20) NOT NULL CHECK (space_type IN ('FAMILY', 'CLAN')),
    family_id UUID REFERENCES families(id) ON DELETE CASCADE,
    clan_id UUID REFERENCES clans(id) ON DELETE CASCADE,
    target_profile_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
    code VARCHAR(16) NOT NULL UNIQUE,
    preset_access_level VARCHAR(20) NOT NULL DEFAULT 'MEMBER'
        CHECK (preset_access_level IN ('ADMIN', 'MANAGER', 'MEMBER', 'VIEWER')),
    is_senior_pairing BOOLEAN DEFAULT FALSE,
    created_by_profile_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
    max_uses INT NOT NULL DEFAULT 1,
    used_count INT NOT NULL DEFAULT 0,
    revoked BOOLEAN DEFAULT FALSE,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 5. Profile Claim Requests (Admin/Clan Head approval when phone isn't pre-matched)
CREATE TABLE IF NOT EXISTS profile_claim_requests (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    space_type VARCHAR(20) NOT NULL CHECK (space_type IN ('FAMILY', 'CLAN')),
    space_id UUID NOT NULL,
    target_profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    requester_account_id UUID NOT NULL REFERENCES auth_accounts(id) ON DELETE CASCADE,
    requester_name VARCHAR(255) NOT NULL,
    requester_phone VARCHAR(24),
    match_reason TEXT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING'
        CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED')),
    reviewed_by_profile_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 6. Audit Log for Duplicate Shadow Profile Merges
CREATE TABLE IF NOT EXISTS profile_merge_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    primary_profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    merged_profile_id UUID NOT NULL,
    merged_profile_snapshot JSONB NOT NULL,
    performed_by_profile_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 7. Row-Level Security on invites and claim requests
ALTER TABLE space_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE profile_claim_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY policy_claim_requests_select ON profile_claim_requests
    FOR SELECT
    USING (
        requester_account_id IN (
            SELECT claimed_by_account_id FROM profiles WHERE id = current_profile_id()
        )
        OR target_profile_id = current_profile_id()
        OR space_id IN (
            SELECT family_id FROM family_members WHERE profile_id = current_profile_id() AND role = 'HEAD'
            UNION
            SELECT clan_id FROM clan_members WHERE profile_id = current_profile_id() AND access_level IN ('ADMIN', 'MANAGER')
        )
    );

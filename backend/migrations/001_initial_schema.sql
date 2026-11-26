-- 001_initial_schema.sql
-- PostgreSQL Schema for Family Hub & Clan Operating System (Compatible with Google Cloud SQL PostgreSQL)

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Dòng họ (Clans)
CREATE TABLE IF NOT EXISTS clans (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    ancestral_hall_address TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tổ ấm đa gia đình (Families / Family Pods)
CREATE TABLE IF NOT EXISTS families (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    clan_id UUID REFERENCES clans(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Hồ sơ cá nhân (Profiles)
CREATE TABLE IF NOT EXISTS profiles (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    full_name VARCHAR(255) NOT NULL,
    gender VARCHAR(10) CHECK (gender IN ('MALE', 'FEMALE', 'OTHER')),
    birth_date DATE,
    is_alive BOOLEAN DEFAULT TRUE,
    death_anniversary_lunar_day INT CHECK (death_anniversary_lunar_day BETWEEN 1 AND 30),
    death_anniversary_lunar_month INT CHECK (death_anniversary_lunar_month BETWEEN 1 AND 12),
    death_anniversary_is_leap BOOLEAN DEFAULT FALSE,
    branch_name VARCHAR(100),
    is_senior_mode_enabled BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Thành viên gia đình (Family Memberships)
CREATE TABLE IF NOT EXISTS family_members (
    family_id UUID REFERENCES families(id) ON DELETE CASCADE,
    profile_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    role VARCHAR(20) NOT NULL CHECK (role IN ('HEAD', 'MEMBER', 'CHILD', 'ELDER')),
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (family_id, profile_id)
);

-- Quan hệ gia đình & phả hệ (Relationships)
CREATE TABLE IF NOT EXISTS relationships (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    from_profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    to_profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    relation_type VARCHAR(20) NOT NULL CHECK (relation_type IN ('PARENT_CHILD', 'SPOUSE')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_no_self_relation CHECK (from_profile_id <> to_profile_id)
);

-- Thu chi & Quỹ gia đình (Expenses)
CREATE TABLE IF NOT EXISTS expenses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    owner_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    family_id UUID REFERENCES families(id) ON DELETE CASCADE,
    amount NUMERIC(14, 2) NOT NULL,
    description TEXT NOT NULL,
    category VARCHAR(50) DEFAULT 'GENERAL',
    is_shared BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Sổ sức khỏe & Bệnh án (Health Records)
CREATE TABLE IF NOT EXISTS health_records (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    details TEXT,
    is_emergency_crucial BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Ủy quyền cấp cứu Break-Glass (Emergency Access Grants)
CREATE TABLE IF NOT EXISTS emergency_grants (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    granted_to_profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    active BOOLEAN DEFAULT TRUE,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Két giấy tờ bảo mật AES-256 (Encrypted Documents)
CREATE TABLE IF NOT EXISTS documents (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    owner_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    family_id UUID REFERENCES families(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    encrypted_payload_aes BYTEA NOT NULL,
    iv BYTEA NOT NULL,
    is_family_vault BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Chỉ mục tối ưu hóa đồ thị phả hệ và truy vấn thời gian thực
CREATE INDEX IF NOT EXISTS idx_rel_from_to ON relationships(from_profile_id, to_profile_id);
CREATE INDEX IF NOT EXISTS idx_rel_to_from ON relationships(to_profile_id, from_profile_id);
CREATE INDEX IF NOT EXISTS idx_expenses_family ON expenses(family_id);
CREATE INDEX IF NOT EXISTS idx_expenses_owner ON expenses(owner_id);
CREATE INDEX IF NOT EXISTS idx_health_profile ON health_records(profile_id);

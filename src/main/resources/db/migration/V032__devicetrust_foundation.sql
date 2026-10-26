-- This checkout ends at V028. V029-V031 belong to a separately supplied archive;
-- do not reconstruct or change those migrations. This forward migration is for this lineage.
CREATE TABLE devicetrust_machine_credential (
    credential_id UUID PRIMARY KEY,
    tenant_id TEXT NOT NULL REFERENCES tenant_master(tenant_id),
    secret_hash TEXT NOT NULL,
    scopes TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    last_used_at TIMESTAMPTZ,
    created_by TEXT NOT NULL
);
CREATE INDEX ON devicetrust_machine_credential(tenant_id, expires_at);

CREATE TABLE devicetrust_onboarding_session (
    session_id UUID PRIMARY KEY,
    tenant_id TEXT NOT NULL REFERENCES tenant_master(tenant_id),
    subscriber_id TEXT NOT NULL,
    portal_session_ref TEXT NOT NULL,
    user_group TEXT NOT NULL,
    identity_category TEXT NOT NULL CHECK (identity_category IN ('INTERNAL','GUEST')),
    ticket_hash TEXT NOT NULL UNIQUE,
    state TEXT NOT NULL CHECK (state IN ('PENDING','CLAIMED','APPROVED','ACTIVE','CANCELLED')),
    expires_at TIMESTAMPTZ NOT NULL,
    public_key_spki TEXT,
    key_fingerprint TEXT,
    activation_challenge TEXT,
    agent_id TEXT,
    platform TEXT CHECK (platform IN ('WINDOWS','MACOS','LINUX','ANDROID','IOS')),
    device_label TEXT,
    device_fingerprint TEXT,
    enrollment_no TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX ON devicetrust_onboarding_session(tenant_id, created_at DESC);

-- Existing records remain unbound and cannot enter V3 without a verified portal flow.
ALTER TABLE device_enrollment DROP CONSTRAINT IF EXISTS device_enrollment_enrollment_method_check;
ALTER TABLE device_enrollment ADD CONSTRAINT device_enrollment_enrollment_method_check
    CHECK (enrollment_method IN ('SETUP_KEY','QR','APP_LINK'));
CREATE TABLE devicetrust_device_binding (
    tenant_id TEXT NOT NULL REFERENCES tenant_master(tenant_id),
    enrollment_no TEXT NOT NULL,
    enrollment_id BIGINT NOT NULL UNIQUE REFERENCES device_enrollment(id),
    session_id UUID NOT NULL UNIQUE REFERENCES devicetrust_onboarding_session(session_id),
    subscriber_id TEXT NOT NULL,
    portal_session_ref TEXT NOT NULL,
    user_group TEXT NOT NULL,
    identity_category TEXT NOT NULL CHECK (identity_category IN ('INTERNAL','GUEST')),
    platform TEXT NOT NULL CHECK (platform IN ('WINDOWS','MACOS','LINUX','ANDROID','IOS')),
    public_key_spki TEXT NOT NULL,
    key_fingerprint TEXT NOT NULL,
    PRIMARY KEY (tenant_id, enrollment_no)
);
CREATE INDEX ON devicetrust_device_binding(tenant_id, subscriber_id, enrollment_no);

CREATE TABLE devicetrust_policy_config (
    tenant_id TEXT PRIMARY KEY REFERENCES tenant_master(tenant_id),
    version BIGINT NOT NULL CHECK (version > 0),
    pass_score INTEGER NOT NULL CHECK (pass_score BETWEEN 0 AND 100),
    max_age_seconds INTEGER NOT NULL CHECK (max_age_seconds BETWEEN 30 AND 86400),
    checks_json TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Versioned policy contents are immutable audit facts, separate from the published pointer.
CREATE TABLE devicetrust_policy_history (
    tenant_id TEXT NOT NULL,
    version BIGINT NOT NULL,
    policy_json TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (tenant_id, version)
);
CREATE TABLE devicetrust_assessment_history (
    tenant_id TEXT NOT NULL,
    enrollment_no TEXT NOT NULL,
    assessment_id UUID NOT NULL,
    subscriber_id TEXT NOT NULL,
    policy_version BIGINT NOT NULL,
    score INTEGER CHECK (score BETWEEN 0 AND 100),
    posture_status TEXT NOT NULL CHECK (posture_status IN ('COMPLIANT','NON_COMPLIANT','UNKNOWN')),
    reasons TEXT NOT NULL,
    findings_json TEXT NOT NULL,
    evidence_json TEXT NOT NULL,
    evidence_origin TEXT NOT NULL,
    platform TEXT NOT NULL,
    collected_at TIMESTAMPTZ NOT NULL,
    assessed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    valid_until TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (tenant_id, assessment_id),
    FOREIGN KEY (tenant_id,enrollment_no) REFERENCES devicetrust_device_binding(tenant_id,enrollment_no)
);
CREATE INDEX ON devicetrust_assessment_history(tenant_id,enrollment_no,collected_at DESC,assessment_id);
CREATE TABLE devicetrust_current_assessment (
    tenant_id TEXT NOT NULL,
    enrollment_no TEXT NOT NULL,
    assessment_id UUID NOT NULL,
    collected_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (tenant_id,enrollment_no),
    FOREIGN KEY (tenant_id,assessment_id) REFERENCES devicetrust_assessment_history(tenant_id,assessment_id),
    FOREIGN KEY (tenant_id,enrollment_no) REFERENCES devicetrust_device_binding(tenant_id,enrollment_no)
);
CREATE TABLE devicetrust_audit (
    id BIGSERIAL PRIMARY KEY,
    tenant_id TEXT,
    event_type TEXT NOT NULL,
    actor TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX ON devicetrust_audit(tenant_id,id DESC);

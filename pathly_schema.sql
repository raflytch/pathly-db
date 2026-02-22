CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- ENUMS
CREATE TYPE user_role AS ENUM ('user', 'poster', 'admin');
CREATE TYPE opportunity_type AS ENUM ('job', 'internship', 'scholarship', 'competition', 'open_project');
CREATE TYPE opportunity_status AS ENUM ('draft', 'published', 'closed');
CREATE TYPE application_status AS ENUM ('applied', 'reviewed', 'accepted', 'rejected');
CREATE TYPE milestone_status AS ENUM ('locked', 'in_progress', 'completed');

-- ============================================================
-- AUTH
-- ============================================================
CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email           VARCHAR(255) NOT NULL UNIQUE,
    full_name       VARCHAR(255) NOT NULL,
    avatar_url      TEXT,
    role            user_role NOT NULL DEFAULT 'user',
    google_id       VARCHAR(255) UNIQUE,
    password_hash   TEXT,
    is_verified     BOOLEAN NOT NULL DEFAULT FALSE,
    -- user profile
    university      VARCHAR(255),
    city            VARCHAR(100),
    current_position VARCHAR(255),
    dream_position  VARCHAR(255),
    skills          TEXT[],
    -- poster profile
    company_name    VARCHAR(255),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE otp_verifications (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email       VARCHAR(255) NOT NULL,
    otp_code    VARCHAR(10) NOT NULL,
    purpose     VARCHAR(50) NOT NULL,           -- 'register' | 'login'
    is_used     BOOLEAN NOT NULL DEFAULT FALSE,
    expires_at  TIMESTAMPTZ NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- CV ANALYZER
-- ============================================================
CREATE TABLE cv_analyses (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    file_name       VARCHAR(255) NOT NULL,
    file_url        TEXT NOT NULL,
    ats_score       SMALLINT CHECK (ats_score BETWEEN 0 AND 100),
    missing_keywords TEXT[],
    section_scores  JSONB,      -- {"experience":85,"skills":70}
    section_feedback JSONB,
    recommendations JSONB,
    is_latest       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- HABIT TRACKER
-- ============================================================
CREATE TABLE habits (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title           VARCHAR(255) NOT NULL,
    category        VARCHAR(100),
    is_ai_suggested BOOLEAN NOT NULL DEFAULT FALSE,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE habit_logs (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    habit_id    UUID NOT NULL REFERENCES habits(id) ON DELETE CASCADE,
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    logged_date DATE NOT NULL,
    is_completed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (habit_id, logged_date)
);

CREATE TABLE habit_streaks (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    current_streak  INTEGER NOT NULL DEFAULT 0,
    longest_streak  INTEGER NOT NULL DEFAULT 0,
    last_check_date DATE,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id)
);

-- ============================================================
-- CAREER QUIZ
-- ============================================================
CREATE TABLE quiz_sessions (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    quiz_type       VARCHAR(50) NOT NULL,       -- 'skill' | 'personality' | 'situational'
    questions       JSONB NOT NULL,
    score           NUMERIC(5,2),
    personality_tags TEXT[],
    skill_scores    JSONB,
    gemini_feedback TEXT,
    completed_at    TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- ROADMAP
-- ============================================================
CREATE TABLE roadmaps (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title               VARCHAR(255) NOT NULL,
    current_position    VARCHAR(255) NOT NULL,
    dream_position      VARCHAR(255) NOT NULL,
    is_public           BOOLEAN NOT NULL DEFAULT FALSE,
    public_slug         VARCHAR(100) UNIQUE,
    completion_pct      NUMERIC(5,2) NOT NULL DEFAULT 0,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE roadmap_milestones (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    roadmap_id  UUID NOT NULL REFERENCES roadmaps(id) ON DELETE CASCADE,
    title       VARCHAR(255) NOT NULL,
    description TEXT,
    skill_tags  TEXT[],
    resources   JSONB,          -- [{"title":"...","url":"...","is_free":true}]
    status      milestone_status NOT NULL DEFAULT 'locked',
    order_index SMALLINT NOT NULL,
    completed_at TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- BADGES & LEADERBOARD
-- ============================================================
CREATE TABLE badges (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code        VARCHAR(100) NOT NULL UNIQUE,    -- 'cv_score_80' | 'streak_7'
    name        VARCHAR(255) NOT NULL,
    description TEXT,
    icon_url    TEXT,
    category    VARCHAR(50),
    points      INTEGER NOT NULL DEFAULT 10,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE user_badges (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    badge_id    UUID NOT NULL REFERENCES badges(id) ON DELETE CASCADE,
    earned_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, badge_id)
);

CREATE TABLE leaderboard_scores (
    user_id         UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    total_points    INTEGER NOT NULL DEFAULT 0,
    badge_count     INTEGER NOT NULL DEFAULT 0,
    university      VARCHAR(255),               -- denormalized biar query cepat
    city            VARCHAR(100),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- OPPORTUNITY RADAR
-- ============================================================
CREATE TABLE opportunities (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    poster_id       UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    title           VARCHAR(255) NOT NULL,
    type            opportunity_type NOT NULL,
    description     TEXT NOT NULL,
    location        VARCHAR(255),
    is_remote       BOOLEAN NOT NULL DEFAULT FALSE,
    city            VARCHAR(100),
    required_skills TEXT[],
    tags            TEXT[],
    deadline        DATE,
    status          opportunity_status NOT NULL DEFAULT 'draft',
    view_count      INTEGER NOT NULL DEFAULT 0,
    application_count INTEGER NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE applications (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    opportunity_id  UUID NOT NULL REFERENCES opportunities(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    cv_url          TEXT,
    cover_letter    TEXT,
    status          application_status NOT NULL DEFAULT 'applied',
    ai_match_score  NUMERIC(5,2),
    applied_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (opportunity_id, user_id)
);

-- ============================================================
-- NOTIFICATIONS
-- ============================================================
CREATE TABLE notifications (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type        VARCHAR(50) NOT NULL,
    title       VARCHAR(255) NOT NULL,
    body        TEXT,
    is_read     BOOLEAN NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ============================================================
-- INDEXES
-- ============================================================

-- users
CREATE INDEX idx_users_role         ON users(role);
CREATE INDEX idx_users_university   ON users(university) WHERE university IS NOT NULL;
CREATE INDEX idx_users_city         ON users(city) WHERE city IS NOT NULL;
CREATE INDEX idx_users_skills       ON users USING GIN(skills);
CREATE INDEX idx_users_name_trgm    ON users USING GIN(full_name gin_trgm_ops);

-- otp
CREATE INDEX idx_otp_email          ON otp_verifications(email, purpose);
CREATE INDEX idx_otp_expires        ON otp_verifications(expires_at);

-- cv_analyses
CREATE INDEX idx_cv_user_id         ON cv_analyses(user_id);
CREATE INDEX idx_cv_latest          ON cv_analyses(user_id, is_latest) WHERE is_latest = TRUE;

-- habits
CREATE INDEX idx_habits_user        ON habits(user_id, is_active);

-- habit_logs
CREATE INDEX idx_hlogs_user_date    ON habit_logs(user_id, logged_date DESC);
CREATE INDEX idx_hlogs_habit        ON habit_logs(habit_id);

-- quiz_sessions
CREATE INDEX idx_quiz_user          ON quiz_sessions(user_id);
CREATE INDEX idx_quiz_completed     ON quiz_sessions(user_id, completed_at DESC);

-- roadmaps
CREATE INDEX idx_road_user          ON roadmaps(user_id);
CREATE INDEX idx_road_public        ON roadmaps(public_slug) WHERE is_public = TRUE;
CREATE INDEX idx_road_dream_trgm    ON roadmaps USING GIN(dream_position gin_trgm_ops);

-- roadmap_milestones
CREATE INDEX idx_mile_roadmap       ON roadmap_milestones(roadmap_id, order_index);
CREATE INDEX idx_mile_skills        ON roadmap_milestones USING GIN(skill_tags);

-- user_badges
CREATE INDEX idx_ubadge_user        ON user_badges(user_id);

-- leaderboard
CREATE INDEX idx_lb_points          ON leaderboard_scores(total_points DESC);
CREATE INDEX idx_lb_university      ON leaderboard_scores(university, total_points DESC) WHERE university IS NOT NULL;
CREATE INDEX idx_lb_city            ON leaderboard_scores(city, total_points DESC) WHERE city IS NOT NULL;

-- opportunities
CREATE INDEX idx_opp_poster         ON opportunities(poster_id);
CREATE INDEX idx_opp_published      ON opportunities(status, created_at DESC) WHERE status = 'published';
CREATE INDEX idx_opp_type           ON opportunities(type, status);
CREATE INDEX idx_opp_deadline       ON opportunities(deadline) WHERE deadline IS NOT NULL;
CREATE INDEX idx_opp_skills         ON opportunities USING GIN(required_skills);
CREATE INDEX idx_opp_tags           ON opportunities USING GIN(tags);
CREATE INDEX idx_opp_title_trgm     ON opportunities USING GIN(title gin_trgm_ops);

-- applications
CREATE INDEX idx_app_opportunity    ON applications(opportunity_id, status);
CREATE INDEX idx_app_user           ON applications(user_id, applied_at DESC);

-- notifications
CREATE INDEX idx_notif_user_unread  ON notifications(user_id, is_read) WHERE is_read = FALSE;
CREATE INDEX idx_notif_user_date    ON notifications(user_id, created_at DESC);
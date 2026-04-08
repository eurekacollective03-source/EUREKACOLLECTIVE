-- ============================================================
-- Mental Health Risk Detection System - Database Schema
-- Project: Early Detection of Mental Health Risks in College Students
-- ============================================================

CREATE DATABASE IF NOT EXISTS mental_health_db;
USE mental_health_db;

-- ============================================================
-- 1. STUDENTS TABLE
--    Stores anonymized student profile info
-- ============================================================
CREATE TABLE students (
    student_id    INT AUTO_INCREMENT PRIMARY KEY,
    username      VARCHAR(100) UNIQUE NOT NULL,        -- anonymized/hashed username
    email         VARCHAR(150) UNIQUE,                 -- optional, for alerts
    college       VARCHAR(200),
    department    VARCHAR(100),
    age_group     ENUM('18-20', '21-23', '24-25', '26+') DEFAULT '18-20',
    is_active     BOOLEAN DEFAULT TRUE,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 2. SOCIAL MEDIA POSTS TABLE
--    Raw anonymized social media text collected for analysis
-- ============================================================
CREATE TABLE social_media_posts (
    post_id       INT AUTO_INCREMENT PRIMARY KEY,
    student_id    INT NOT NULL,
    platform      ENUM('twitter', 'reddit', 'facebook', 'instagram', 'other') DEFAULT 'other',
    post_text     TEXT NOT NULL,                       -- raw social media text
    post_time     DATETIME,                            -- original post timestamp
    collected_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    is_processed  BOOLEAN DEFAULT FALSE,               -- whether NLP has run on it
    FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE
);

-- ============================================================
-- 3. ANALYSIS RESULTS TABLE
--    NLP & ML model output for each post
-- ============================================================
CREATE TABLE analysis_results (
    result_id         INT AUTO_INCREMENT PRIMARY KEY,
    post_id           INT NOT NULL,
    student_id        INT NOT NULL,

    -- Sentiment scores (range: -1.0 to 1.0)
    sentiment_score   FLOAT,                           -- overall polarity
    sentiment_label   ENUM('positive', 'negative', 'neutral') DEFAULT 'neutral',

    -- Emotion detection
    emotion           ENUM('sadness', 'anger', 'fear', 'joy', 'disgust', 'surprise', 'neutral') DEFAULT 'neutral',
    emotion_confidence FLOAT,                          -- 0.0 to 1.0

    -- Risk classification
    risk_level        ENUM('low', 'moderate', 'high') DEFAULT 'low',
    risk_score        FLOAT,                           -- 0.0 to 1.0 (ML model output probability)
    model_used        VARCHAR(100),                    -- e.g., 'BERT', 'RoBERTa', 'SVM'

    -- LIWC-style features
    word_count        INT,
    negative_word_ratio FLOAT,
    first_person_ratio  FLOAT,                        -- I, me, my usage (depression indicator)
    posting_hour      TINYINT,                         -- 0-23, unusual hours flag

    analyzed_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES social_media_posts(post_id) ON DELETE CASCADE,
    FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE
);

-- ============================================================
-- 4. RISK ALERTS TABLE
--    Alerts triggered for high-risk students → counselors
-- ============================================================
CREATE TABLE risk_alerts (
    alert_id      INT AUTO_INCREMENT PRIMARY KEY,
    student_id    INT NOT NULL,
    result_id     INT NOT NULL,
    alert_type    ENUM('high_risk', 'suicidal_ideation', 'crisis', 'moderate_watch') NOT NULL,
    alert_message TEXT,
    is_resolved   BOOLEAN DEFAULT FALSE,
    resolved_by   VARCHAR(100),                        -- counselor name/ID
    resolved_at   DATETIME,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE,
    FOREIGN KEY (result_id) REFERENCES analysis_results(result_id) ON DELETE CASCADE
);

-- ============================================================
-- 5. COUNSELORS TABLE
--    Counseling staff who receive alerts
-- ============================================================
CREATE TABLE counselors (
    counselor_id  INT AUTO_INCREMENT PRIMARY KEY,
    name          VARCHAR(150) NOT NULL,
    email         VARCHAR(150) UNIQUE NOT NULL,
    phone         VARCHAR(20),
    department    VARCHAR(100),
    is_active     BOOLEAN DEFAULT TRUE,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 6. COUNSELOR ASSIGNMENTS TABLE
--    Which counselor handles which student alert
-- ============================================================
CREATE TABLE counselor_assignments (
    assignment_id  INT AUTO_INCREMENT PRIMARY KEY,
    counselor_id   INT NOT NULL,
    alert_id       INT NOT NULL,
    assigned_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    notes          TEXT,
    FOREIGN KEY (counselor_id) REFERENCES counselors(counselor_id),
    FOREIGN KEY (alert_id) REFERENCES risk_alerts(alert_id)
);

-- ============================================================
-- 7. CHATBOT INTERACTIONS TABLE
--    Logs every conversation from chatbot.html
-- ============================================================
CREATE TABLE chatbot_interactions (
    interaction_id INT AUTO_INCREMENT PRIMARY KEY,
    session_id     VARCHAR(100) NOT NULL,              -- browser session ID
    student_id     INT,                                -- NULL if anonymous user
    user_message   TEXT NOT NULL,
    bot_response   TEXT NOT NULL,
    timestamp      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE SET NULL
);

-- ============================================================
-- 8. MODEL PERFORMANCE TABLE
--    Track ML model accuracy over time
-- ============================================================
CREATE TABLE model_performance (
    perf_id       INT AUTO_INCREMENT PRIMARY KEY,
    model_name    VARCHAR(100) NOT NULL,
    accuracy      FLOAT,
    precision_val FLOAT,
    recall_val    FLOAT,
    f1_score      FLOAT,
    auc_roc       FLOAT,
    dataset_size  INT,
    trained_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    notes         TEXT
);

-- ============================================================
-- SAMPLE DATA (for testing)
-- ============================================================
INSERT INTO students (username, email, college, department, age_group) VALUES
('student_a1b2', 'counseling@college.edu', 'State University', 'Computer Science', '18-20'),
('student_c3d4', NULL, 'State University', 'Psychology', '21-23'),
('student_e5f6', NULL, 'City College', 'Engineering', '21-23');

INSERT INTO counselors (name, email, phone, department) VALUES
('Dr. Sarah Johnson', 'sjohnson@college.edu', '555-0101', 'Student Wellness'),
('Mr. Raj Patel', 'rpatel@college.edu', '555-0102', 'Mental Health Services');

INSERT INTO model_performance (model_name, accuracy, precision_val, recall_val, f1_score, auc_roc, dataset_size) VALUES
('BERT-base', 0.87, 0.84, 0.86, 0.85, 0.91, 5000),
('RoBERTa', 0.89, 0.87, 0.88, 0.875, 0.93, 5000),
('SVM-baseline', 0.78, 0.75, 0.79, 0.764, 0.82, 5000);

-- ============================================================
-- USEFUL QUERIES
-- ============================================================

-- Get all high-risk students with unresolved alerts
-- SELECT s.username, ra.alert_type, ra.created_at
-- FROM risk_alerts ra JOIN students s ON ra.student_id = s.student_id
-- WHERE ra.is_resolved = FALSE AND ra.alert_type IN ('high_risk', 'crisis');

-- Get sentiment trend for a student
-- SELECT DATE(analyzed_at) as date, AVG(sentiment_score) as avg_sentiment
-- FROM analysis_results WHERE student_id = 1
-- GROUP BY DATE(analyzed_at) ORDER BY date;

-- Get chatbot interaction summary
-- SELECT DATE(timestamp) as date, COUNT(*) as total_chats
-- FROM chatbot_interactions GROUP BY DATE(timestamp);

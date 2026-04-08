from flask import Flask, request, jsonify
from flask_cors import CORS
import mysql.connector
import uuid
from datetime import datetime

app = Flask(__name__)
CORS(app)  # Allow requests from your HTML frontend

# ============================================================
# DATABASE CONFIGURATION
# Change these values to match your MySQL setup
# ============================================================
DB_CONFIG = {
    'host': 'localhost',
    'user': 'root',          # your MySQL username
    'password': 'your_password',  # your MySQL password
    'database': 'mental_health_db'
}

def get_db_connection():
    """Create and return a MySQL database connection."""
    conn = mysql.connector.connect(**DB_CONFIG)
    return conn


# ============================================================
# ROUTE 1: Save chatbot conversation to database
# Called by chatbot.html when user sends a message
# ============================================================
@app.route('/api/chat', methods=['POST'])
def save_chat():
    data = request.get_json()
    user_message = data.get('user_message', '')
    bot_response  = data.get('bot_response', '')
    session_id    = data.get('session_id', str(uuid.uuid4()))
    student_id    = data.get('student_id', None)  # optional

    conn = get_db_connection()
    cursor = conn.cursor()
    cursor.execute("""
        INSERT INTO chatbot_interactions (session_id, student_id, user_message, bot_response)
        VALUES (%s, %s, %s, %s)
    """, (session_id, student_id, user_message, bot_response))
    conn.commit()
    cursor.close()
    conn.close()

    return jsonify({'status': 'success', 'message': 'Chat saved'})


# ============================================================
# ROUTE 2: Analyze a social media post & save results
# Called by your Python NLP analysis script
# ============================================================
@app.route('/api/analyze', methods=['POST'])
def analyze_post():
    data = request.get_json()
    student_id   = data.get('student_id')
    post_text    = data.get('post_text')
    platform     = data.get('platform', 'other')
    post_time    = data.get('post_time', datetime.now().strftime('%Y-%m-%d %H:%M:%S'))

    if not student_id or not post_text:
        return jsonify({'error': 'student_id and post_text are required'}), 400

    conn = get_db_connection()
    cursor = conn.cursor()

    # Save raw post
    cursor.execute("""
        INSERT INTO social_media_posts (student_id, platform, post_text, post_time, is_processed)
        VALUES (%s, %s, %s, %s, FALSE)
    """, (student_id, platform, post_text, post_time))
    post_id = cursor.lastrowid

    # --- Run your NLP analysis here ---
    # This is a placeholder — replace with your actual ML model
    sentiment_score = -0.6   # example: negative
    sentiment_label = 'negative'
    emotion         = 'sadness'
    risk_score      = 0.78
    risk_level      = 'high' if risk_score > 0.7 else ('moderate' if risk_score > 0.4 else 'low')
    model_used      = 'BERT-base'
    word_count      = len(post_text.split())
    # -----------------------------------

    # Save analysis result
    cursor.execute("""
        INSERT INTO analysis_results
        (post_id, student_id, sentiment_score, sentiment_label, emotion,
         risk_level, risk_score, model_used, word_count, analyzed_at)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, NOW())
    """, (post_id, student_id, sentiment_score, sentiment_label, emotion,
          risk_level, risk_score, model_used, word_count))
    result_id = cursor.lastrowid

    # Mark post as processed
    cursor.execute("UPDATE social_media_posts SET is_processed=TRUE WHERE post_id=%s", (post_id,))

    # Trigger alert if high risk
    if risk_level == 'high':
        cursor.execute("""
            INSERT INTO risk_alerts (student_id, result_id, alert_type, alert_message)
            VALUES (%s, %s, 'high_risk', %s)
        """, (student_id, result_id, f'High risk detected. Score: {risk_score:.2f}'))

    conn.commit()
    cursor.close()
    conn.close()

    return jsonify({
        'status': 'success',
        'post_id': post_id,
        'risk_level': risk_level,
        'risk_score': risk_score,
        'sentiment': sentiment_label,
        'emotion': emotion
    })


# ============================================================
# ROUTE 3: Get dashboard stats (for your dashboard page)
# ============================================================
@app.route('/api/dashboard', methods=['GET'])
def dashboard_stats():
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    cursor.execute("SELECT COUNT(*) as total FROM students WHERE is_active=TRUE")
    total_students = cursor.fetchone()['total']

    cursor.execute("""
        SELECT risk_level, COUNT(*) as count
        FROM analysis_results
        GROUP BY risk_level
    """)
    risk_distribution = cursor.fetchall()

    cursor.execute("""
        SELECT COUNT(*) as count FROM risk_alerts
        WHERE is_resolved = FALSE
    """)
    unresolved_alerts = cursor.fetchone()['count']

    cursor.execute("""
        SELECT AVG(accuracy) as avg_accuracy FROM model_performance
    """)
    model_accuracy = cursor.fetchone()['avg_accuracy']

    cursor.close()
    conn.close()

    return jsonify({
        'total_students': total_students,
        'risk_distribution': risk_distribution,
        'unresolved_alerts': unresolved_alerts,
        'model_accuracy': round(model_accuracy or 0, 2)
    })


# ============================================================
# ROUTE 4: Get all unresolved alerts (for counselors)
# ============================================================
@app.route('/api/alerts', methods=['GET'])
def get_alerts():
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    cursor.execute("""
        SELECT ra.alert_id, s.username, ra.alert_type, ra.alert_message, ra.created_at
        FROM risk_alerts ra
        JOIN students s ON ra.student_id = s.student_id
        WHERE ra.is_resolved = FALSE
        ORDER BY ra.created_at DESC
    """)
    alerts = cursor.fetchall()
    cursor.close()
    conn.close()
    return jsonify(alerts)


# ============================================================
# ROUTE 5: Resolve an alert
# ============================================================
@app.route('/api/alerts/<int:alert_id>/resolve', methods=['POST'])
def resolve_alert(alert_id):
    data = request.get_json()
    resolved_by = data.get('resolved_by', 'Counselor')

    conn = get_db_connection()
    cursor = conn.cursor()
    cursor.execute("""
        UPDATE risk_alerts
        SET is_resolved=TRUE, resolved_by=%s, resolved_at=NOW()
        WHERE alert_id=%s
    """, (resolved_by, alert_id))
    conn.commit()
    cursor.close()
    conn.close()
    return jsonify({'status': 'resolved'})


if __name__ == '__main__':
    app.run(debug=True, port=5000)

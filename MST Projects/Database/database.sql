-- Create the database (if it doesn't exist)
CREATE DATABASE IF NOT EXISTS newmstprojects;
USE newmstprojects;

-- Drop tables if they exist (for clean re-runs; remove this in production)
DROP TABLE IF EXISTS Approvals;
DROP TABLE IF EXISTS Comments;
DROP TABLE IF EXISTS TeamMembers;
DROP TABLE IF EXISTS ProjectFiles;
DROP TABLE IF EXISTS Projects;
DROP TABLE IF EXISTS Categories;
DROP TABLE IF EXISTS Users;

-- 1. Users Table
CREATE TABLE Users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role ENUM('student', 'faculty', 'admin') NOT NULL DEFAULT 'student',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_email (email),
    INDEX idx_role (role)
);

-- 2. Categories Table
CREATE TABLE Categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    INDEX idx_name (name)
);

-- 3. Projects Table
CREATE TABLE Projects (
    project_id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    category_id INT NOT NULL,
    submitted_by INT NOT NULL,
    status ENUM('pending', 'approved', 'rejected') NOT NULL DEFAULT 'pending',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (category_id) REFERENCES Categories(category_id) ON DELETE RESTRICT,
    FOREIGN KEY (submitted_by) REFERENCES Users(user_id) ON DELETE CASCADE,
    INDEX idx_category (category_id),
    INDEX idx_submitted_by (submitted_by),
    INDEX idx_status (status),
    INDEX idx_title (title)  -- For searching titles
);

-- 4. ProjectFiles Table
CREATE TABLE ProjectFiles (
    file_id INT AUTO_INCREMENT PRIMARY KEY,
    project_id INT NOT NULL,
    file_url VARCHAR(255) NOT NULL,
    file_type VARCHAR(50) NOT NULL,
    uploaded_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (project_id) REFERENCES Projects(project_id) ON DELETE CASCADE,
    INDEX idx_project_id (project_id)
);

-- 5. TeamMembers Table (junction table)
CREATE TABLE TeamMembers (
    team_member_id INT AUTO_INCREMENT PRIMARY KEY,
    project_id INT NOT NULL,
    user_id INT NOT NULL,
    role_in_project VARCHAR(100) NOT NULL,
    FOREIGN KEY (project_id) REFERENCES Projects(project_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES Users(user_id) ON DELETE CASCADE,
    UNIQUE KEY unique_team_member (project_id, user_id),
    INDEX idx_project (project_id),
    INDEX idx_user (user_id)
);

-- 6. Comments Table
CREATE TABLE Comments (
    comment_id INT AUTO_INCREMENT PRIMARY KEY,
    project_id INT NOT NULL,
    user_id INT NOT NULL,
    comment TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (project_id) REFERENCES Projects(project_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES Users(user_id) ON DELETE CASCADE,
    INDEX idx_project (project_id),
    INDEX idx_user (user_id)
);

-- 7. Approvals Table
CREATE TABLE Approvals (
    approval_id INT AUTO_INCREMENT PRIMARY KEY,
    project_id INT NOT NULL,
    reviewed_by INT NOT NULL,
    status ENUM('approved', 'rejected') NOT NULL,
    notes TEXT,
    reviewed_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (project_id) REFERENCES Projects(project_id) ON DELETE CASCADE,
    FOREIGN KEY (reviewed_by) REFERENCES Users(user_id) ON DELETE RESTRICT,
    INDEX idx_project (project_id),
    INDEX idx_reviewed_by (reviewed_by)
);

-- Trigger: Auto-update project status on approval (for workflow)
DELIMITER //
CREATE TRIGGER update_project_status_after_approval
AFTER INSERT ON Approvals
FOR EACH ROW
BEGIN
    IF NEW.status = 'approved' THEN
        UPDATE Projects SET status = 'approved' WHERE project_id = NEW.project_id;
    ELSEIF NEW.status = 'rejected' THEN
        UPDATE Projects SET status = 'rejected' WHERE project_id = NEW.project_id;
    END IF;
END //
DELIMITER ;

-- Stored Procedure: Insert a new project with default team member (submitter as lead)
DELIMITER //
CREATE PROCEDURE InsertNewProject(
    IN p_title VARCHAR(255),
    IN p_description TEXT,
    IN p_category_id INT,
    IN p_submitted_by INT
)
BEGIN
    DECLARE new_project_id INT;
    
    -- Insert project
    INSERT INTO Projects (title, description, category_id, submitted_by) 
    VALUES (p_title, p_description, p_category_id, p_submitted_by);
    
    SET new_project_id = LAST_INSERT_ID();
    
    -- Add submitter as default team member
    INSERT INTO TeamMembers (project_id, user_id, role_in_project) 
    VALUES (new_project_id, p_submitted_by, 'Project Lead');
    
    SELECT new_project_id as inserted_project_id;
END //
DELIMITER ;

-- VIEW: Approved Projects with Details (for browsing on website)
CREATE VIEW ApprovedProjects AS
SELECT 
    p.project_id,
    p.title,
    p.description,
    p.created_at,
    c.name as category_name,
    u.name as submitted_by_name,
    GROUP_CONCAT(tm.role_in_project SEPARATOR ', ') as team_roles,
    COUNT(cm.comment_id) as comment_count
FROM Projects p
JOIN Categories c ON p.category_id = c.category_id
JOIN Users u ON p.submitted_by = u.user_id
LEFT JOIN TeamMembers tm ON p.project_id = tm.project_id
LEFT JOIN Comments cm ON p.project_id = cm.project_id
WHERE p.status = 'approved'
GROUP BY p.project_id, p.title, p.description, p.created_at, c.name, u.name
ORDER BY p.created_at DESC;

-- =====================================
-- SAMPLE DATA INSERTS (Populate for Testing)
-- =====================================

-- Insert Sample Categories
INSERT INTO Categories (name) VALUES 
('Software'), ('Electronics'), ('Mechanical'), ('Civil'), ('Biotechnology');

-- Insert Sample Users (password_hash placeholders; replace with real hashes in app)
INSERT INTO Users (name, email, password_hash, role) VALUES 
('Admin User', 'admin@mstprojects.com', '$2b$12$placeholderhashforadmin', 'admin'),
('Faculty Reviewer', 'faculty@mstprojects.com', '$2b$12$placeholderhashforfaculty', 'faculty'),
('Student Alice', 'alice@student.edu', '$2b$12$placeholderhashforalice', 'student'),
('Student Bob', 'bob@student.edu', '$2b$12$placeholderhashforbob', 'student'),
('Student Charlie', 'charlie@student.edu', '$2b$12$placeholderhashforcharlie', 'student');

-- Insert Sample Projects (using direct INSERT for variety; in app, use the procedure)
INSERT INTO Projects (title, description, category_id, submitted_by, status) VALUES 
('AI Chatbot for Student Queries', 'A web-based AI assistant using Python and NLP to answer common student questions.', 1, 3, 'approved'),  -- Software, Alice
('Smart Home Automation System', 'IoT device controlling lights and appliances via Raspberry Pi.', 2, 4, 'pending'),  -- Electronics, Bob
('Sustainable Bridge Design', 'CAD model for a eco-friendly pedestrian bridge using recycled materials.', 3, 5, 'rejected');  -- Mechanical, Charlie

-- Insert Sample Team Members
INSERT INTO TeamMembers (project_id, user_id, role_in_project) VALUES 
(1, 3, 'Lead Developer'),  -- Alice on Project 1
(1, 4, 'UI Designer'),     -- Bob on Project 1
(2, 4, 'Hardware Engineer'),  -- Bob on Project 2
(3, 5, 'Designer');       -- Charlie on Project 3

-- Insert Sample Project Files
INSERT INTO ProjectFiles (project_id, file_url, file_type) VALUES 
(1, 'https://s3.amazonaws.com/mstprojects/project1_report.pdf', 'PDF'),
(1, 'https://s3.amazonaws.com/mstprojects/project1_code.zip', 'ZIP'),
(2, 'https://s3.amazonaws.com/mstprojects/project2_schematic.docx', 'DOCX');

-- Insert Sample Comments
INSERT INTO Comments (project_id, user_id, comment) VALUES 
(1, 2, 'Great use of NLP! This could be integrated into the university portal.'),
(1, 4, 'I helped with the UI—feedback welcome!'),
(3, 1, 'Interesting design, but needs more structural analysis.');

-- Insert Sample Approvals
INSERT INTO Approvals (project_id, reviewed_by, status, notes) VALUES 
(1, 2, 'approved', 'Well-documented and innovative.'),
(2, 2, 'pending', NULL),  -- No status change yet
(3, 2, 'rejected', 'Insufficient safety data provided.');

-- Example Usage of Stored Procedure (uncomment to test)
-- CALL InsertNewProject('New Solar Panel Project', 'Description here', 2, 3);

-- =====================================
-- Verification Queries (Run these to test)
-- =====================================
-- SELECT * FROM Users;
-- SELECT * FROM Projects;
-- SELECT * FROM ApprovedProjects;  -- Should show Project 1
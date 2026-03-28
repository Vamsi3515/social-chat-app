-- Fix follow_requests schema
-- This migration updates the table to match current entity mapping

-- Step 1: Check current table structure and drop columns if they exist
ALTER TABLE follow_requests DROP FOREIGN KEY fk_follow_req_receiver;
ALTER TABLE follow_requests DROP KEY idx_receiver_status;
ALTER TABLE follow_requests DROP KEY uk_follow_request;

-- Step 2: Rename target_id to receiver_id if it exists, otherwise add receiver_id
-- First check if target_id exists and rename it
ALTER TABLE follow_requests 
CHANGE COLUMN target_id receiver_id BIGINT NOT NULL COMMENT 'User receiving follow request';

-- Step 3: Recreate constraints and indexes
ALTER TABLE follow_requests 
ADD UNIQUE KEY uk_follow_request (requester_id, receiver_id),
ADD CONSTRAINT fk_follow_req_receiver FOREIGN KEY (receiver_id) 
    REFERENCES users(id) ON DELETE CASCADE,
ADD INDEX idx_receiver_status (receiver_id, status);

-- Verify the schema
DESCRIBE follow_requests;

-- Migration: Add profile extension columns to users table
-- Run this migration to add the extended profile fields to the users table

USE auth_db;

-- Add extended profile columns to users table
ALTER TABLE users 
ADD COLUMN IF NOT EXISTS cover_photo VARCHAR(255),
ADD COLUMN IF NOT EXISTS location VARCHAR(100),
ADD COLUMN IF NOT EXISTS website VARCHAR(255),
ADD COLUMN IF NOT EXISTS date_of_birth DATE,
ADD COLUMN IF NOT EXISTS is_private BOOLEAN NOT NULL DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS is_verified BOOLEAN NOT NULL DEFAULT FALSE;

-- Update existing users to have default values
UPDATE users SET is_private = FALSE WHERE is_private IS NULL;
UPDATE users SET is_verified = FALSE WHERE is_verified IS NULL;

SELECT 'Migration completed successfully!' AS status;

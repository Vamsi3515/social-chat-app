# Apply Schema to RDS via AWS Console
# ========================================

## Option 1: Using AWS RDS Query Editor (Easiest)

1. Go to AWS RDS Console: https://console.aws.amazon.com/rds/
2. Click on your database: `social-media-db`
3. Click "Query Editor" button
4. Enter credentials:
   - Database: `social_app`
   - Username: `admin`
   - Password: `SecurePass123!`
5. Copy and paste the entire `schema.sql` file content
6. Click "Run" to execute

## Option 2: Using MySQL Workbench

1. Download MySQL Workbench: https://dev.mysql.com/downloads/workbench/
2. Create new connection:
   - Hostname: `social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com`
   - Port: `3306`
   - Username: `admin`
   - Password: `SecurePass123!`
3. Open `schema.sql` file
4. Execute the SQL

## Option 3: Via EC2 Instance (When instances are running)

1. SSH into any EC2 instance:
   ```bash
   ssh -i social-media-key.pem ubuntu@<EC2-IP>
   ```

2. Install MySQL client if needed:
   ```bash
   sudo apt-get update
   sudo apt-get install mysql-client -y
   ```

3. Copy schema.sql to EC2 (from your local machine):
   ```bash
   scp -i social-media-key.pem schema.sql ubuntu@<EC2-IP>:~
   ```

4. Apply schema from EC2:
   ```bash
   mysql -h social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com \
         -u admin \
         -p \
         social_app < schema.sql
   ```
   (Password: SecurePass123!)

## After Schema is Applied

Run the deployment script:
```
redeploy-backend-simple.bat
```

This will:
- Build all services
- Upload JARs to S3  
- Start EC2 instances
- Auto-deploy updated services

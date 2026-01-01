# Deploy using AWS CLI Send-Command (No SSH needed)
# This sends commands directly via AWS API

$INSTANCE_ID = "i-0139d8ec8d73b924f"

Write-Host "======================================" -ForegroundColor Cyan
Write-Host " Deploying Backend Services" -ForegroundColor Cyan
Write-Host "======================================" -ForegroundColor Cyan
Write-Host ""

# First, we need to add an IAM role to the instance
Write-Host "Setting up IAM role for instance..." -ForegroundColor Yellow

# Create IAM role
$roleName = "EC2-SSM-Role"
Write-Host "Creating IAM role: $roleName"

$trustPolicy = @"
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "ec2.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }]
}
"@

aws iam create-role --role-name $roleName --assume-role-policy-document $trustPolicy 2>$null

# Attach SSM policy
Write-Host "Attaching SSM policy..."
aws iam attach-role-policy --role-name $roleName --policy-arn "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" 2>$null

# Attach S3 read policy
aws iam attach-role-policy --role-name $roleName --policy-arn "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess" 2>$null

# Create instance profile
Write-Host "Creating instance profile..."
aws iam create-instance-profile --instance-profile-name $roleName 2>$null

# Add role to profile
aws iam add-role-to-instance-profile --instance-profile-name $roleName --role-name $roleName 2>$null

Start-Sleep -Seconds 10

# Associate with instance
Write-Host "Associating IAM role with EC2 instance..."
aws ec2 associate-iam-instance-profile --instance-id $INSTANCE_ID --iam-instance-profile "Name=$roleName"

Write-Host ""
Write-Host "Waiting 30 seconds for SSM agent to register..." -ForegroundColor Yellow
Start-Sleep -Seconds 30

# Now send deployment command
Write-Host ""
Write-Host "Sending deployment command..." -ForegroundColor Green

$commandId = aws ssm send-command `
    --instance-ids $INSTANCE_ID `
    --document-name "AWS-RunShellScript" `
    --parameters commands="curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/simple-deploy.sh | bash" `
    --query "Command.CommandId" `
    --output text

if ($LASTEXITCODE -eq 0) {
    Write-Host "Command sent! Command ID: $commandId" -ForegroundColor Green
    Write-Host ""
    Write-Host "Checking command status in 60 seconds..." -ForegroundColor Yellow
    Start-Sleep -Seconds 60
    
    aws ssm get-command-invocation --command-id $commandId --instance-id $INSTANCE_ID
} else {
    Write-Host ""
    Write-Host "SSM command failed. The IAM role might need more time." -ForegroundColor Red
    Write-Host ""
    Write-Host "Try running this command again in 2 minutes:" -ForegroundColor Yellow
    Write-Host "  .\deploy-via-ssm.ps1" -ForegroundColor White
}

Write-Host ""
Write-Host "======================================" -ForegroundColor Cyan

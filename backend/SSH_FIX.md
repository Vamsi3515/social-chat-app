# Fix SSH Connection to EC2

## Problem
Your EC2 instance SSH daemon is not responding properly. The connection times out during "banner exchange".

## Solutions (in order of preference)

### Solution 1: Stop and Start the Instance (Restarts SSH daemon)

```bash
aws ec2 stop-instances --instance-ids i-0139d8ec8d73b924f
aws ec2 wait instance-stopped --instance-ids i-0139d8ec8d73b924f
aws ec2 start-instances --instance-ids i-0139d8ec8d73b924f
aws ec2 wait instance-running --instance-ids i-0139d8ec8d73b924f
```

Then try SSH:
```bash
ssh -i "C:\Users\gidut\Downloads\social-media-key.pem" ec2-user@3.215.183.220
```

### Solution 2: Use PuTTY (More reliable on Windows)

1. Download PuTTY: https://www.putty.org/
2. Convert PEM to PPK:
   - Open PuTTYgen
   - Click "Load" and select `social-media-key.pem`
   - Click "Save private key" as `social-media-key.ppk`
3. Open PuTTY:
   - Host: `ec2-user@3.215.183.220`
   - Port: `22`
   - Connection > SSH > Auth > Credentials: Browse to `social-media-key.ppk`
   - Click "Open"

### Solution 3: Deploy via SSM (No SSH)

```powershell
.\deploy-via-ssm.ps1
```

This will:
- Add IAM role to instance
- Use AWS Systems Manager to send commands
- Deploy without SSH

### Solution 4: Recreate Instance with Working SSH

The SSH daemon might be broken. Consider:
1. Create new EC2 instance
2. Deploy there instead

Would you like me to create a new instance for you?

## Current Issue Details

- **Connection**: Network connection works (port 22 reachable)
- **Problem**: SSH daemon not responding (times out during banner exchange)
- **Likely cause**: SSH daemon crashed or not running on EC2
- **Fix**: Restart instance (stop/start) or use alternative method

## EC2 Deployment Instructions

Since SSH is timing out from your location, use **AWS Console** to complete deployment:

### Option 1: EC2 Instance Connect (Recommended - No SSH key needed)

1. Go to: https://console.aws.amazon.com/ec2/
2. Find instance `i-0139d8ec8d73b924f`
3. Click **Connect** button → **EC2 Instance Connect** tab
4. Click **Connect**
5. In the terminal that opens, paste this command:

```bash
aws s3 cp s3://social-media-gidut-54513/scripts/deploy-from-s3.sh /tmp/ && bash /tmp/deploy-from-s3.sh
```

### Option 2: Session Manager (No ports needed)

1. Go to: https://console.aws.amazon.com/systems-manager/session-manager
2. Click **Start session**
3. Select instance `i-0139d8ec8d73b924f`
4. Run the same command above

### After Deployment

Test the services:
- Auth: http://3.215.183.220:8081/actuator/health
- Social: http://3.215.183.220:8082/actuator/health
- Gateway: http://3.215.183.220:8080/actuator/health

Or run: `health-check.bat`

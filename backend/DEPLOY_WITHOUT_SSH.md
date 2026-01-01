# Alternative Deployment Methods (No SSH from Windows)

## Method 1: AWS Console - EC2 Instance Connect (EASIEST) ⭐

1. Go to AWS Console: https://console.aws.amazon.com/ec2/
2. Click on **Instances**
3. Select instance: **auth-service** (i-0139d8ec8d73b924f)
4. Click **Connect** button at top
5. Select **EC2 Instance Connect** tab
6. Click **Connect** button

7. **In the browser terminal, paste this ONE command:**

```bash
curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/manual-deploy.sh | bash
```

That's it! No SSH client needed.

---

## Method 2: Direct Commands via AWS Console

If Method 1 doesn't work, run these commands one by one in EC2 Instance Connect:

```bash
# 1. Install Java 17
sudo yum install -y java-17-amazon-corretto

# 2. Create directories
sudo mkdir -p /opt/auth-service /opt/social-service /opt/api-gateway
sudo chown -R ec2-user:ec2-user /opt/auth-service /opt/social-service /opt/api-gateway

# 3. Download JARs
aws s3 cp s3://social-media-gidut-54513/jars/auth-service.jar /opt/auth-service/auth-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/social-service.jar /opt/social-service/social-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/api-gateway.jar /opt/api-gateway/api-gateway.jar

# 4. Download configs
aws s3 cp s3://social-media-gidut-54513/config/auth-service.env /opt/auth-service/auth-service.env
aws s3 cp s3://social-media-gidut-54513/config/social-service.env /opt/social-service/social-service.env
aws s3 cp s3://social-media-gidut-54513/config/api-gateway.env /opt/api-gateway/api-gateway.env

# 5. Run auth-service
cd /opt/auth-service
nohup java -jar auth-service.jar > auth-service.log 2>&1 &

# Wait 10 seconds
sleep 10

# 6. Run social-service
cd /opt/social-service
nohup java -jar social-service.jar > social-service.log 2>&1 &

# Wait 10 seconds
sleep 10

# 7. Run api-gateway
cd /opt/api-gateway
nohup java -jar api-gateway.jar > api-gateway.log 2>&1 &

# 8. Check if running
sleep 10
ps aux | grep java

# 9. Test health
curl http://localhost:8081/actuator/health
curl http://localhost:8082/actuator/health
curl http://localhost:8080/actuator/health
```

---

## Method 3: PowerShell SSH (Try different syntax)

From PowerShell (not CMD):

```powershell
ssh -i C:\Users\gidut\Downloads\social-media-key.pem ec2-user@3.215.183.220
```

---

## Method 4: Test from Your PC (Check if services are already running)

Maybe services are already running? Test from your Windows machine:

```bash
curl http://3.215.183.220:8080/actuator/health
curl http://3.215.183.220:8081/actuator/health
curl http://3.215.183.220:8082/actuator/health
```

---

## Why SSH is Hanging

Possible reasons:
1. **Firewall/Network**: Your network might be blocking outbound SSH (port 22)
2. **VPN/Proxy**: Corporate network blocking SSH
3. **Windows Firewall**: Blocking SSH connections
4. **Key format**: PEM file might need conversion

## Quick Test

Try this to see if you can reach the instance at all:

```bash
ping 3.215.183.220
telnet 3.215.183.220 22
```

---

## Recommendation

✅ **Use Method 1 (AWS Console EC2 Instance Connect)** - It's browser-based, no SSH client needed, and always works!

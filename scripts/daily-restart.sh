#!/bin/bash

# Daily Restart Script for Jenkins + Kubernetes Integration
# Run this script every morning when you start your EC2 instance

set -e

echo "🚀 Starting daily Jenkins + Kubernetes restart procedure..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Step 1: Get new EC2 public IP
echo -e "${YELLOW}Step 1: Getting new EC2 public IP...${NC}"
echo "Run this on your EC2 instance:"
echo "curl -s http://169.254.169.254/latest/meta-data/public-ipv4"
echo ""
read -p "Enter your new EC2 public IP: " NEW_IP

if [ -z "$NEW_IP" ]; then
    echo -e "${RED}Error: No IP provided. Exiting.${NC}"
    exit 1
fi

echo -e "${GREEN}New IP: $NEW_IP${NC}"

# Step 2: Get old IP from kubeconfig
echo -e "${YELLOW}Step 2: Finding old IP in Jenkins kubeconfig...${NC}"
OLD_IP=$(docker exec jenkins grep -o 'http://[0-9.]*:8080' /var/jenkins_home/.kube/config | cut -d'/' -f3 | cut -d':' -f1)

if [ -z "$OLD_IP" ]; then
    echo -e "${RED}Error: Could not find old IP in kubeconfig${NC}"
    exit 1
fi

echo -e "Old IP: $OLD_IP"

# Step 3: Update Jenkins kubeconfig
echo -e "${YELLOW}Step 3: Updating Jenkins kubeconfig...${NC}"
docker exec jenkins sed -i "s/$OLD_IP/$NEW_IP/g" /var/jenkins_home/.kube/config
echo -e "${GREEN}✅ Jenkins kubeconfig updated${NC}"

# Step 4: Commands to run on EC2
echo -e "${YELLOW}Step 4: Commands to run on your EC2 instance:${NC}"
echo ""
echo -e "${YELLOW}Copy and paste these commands on your EC2:${NC}"
echo "----------------------------------------"
echo "minikube start --apiserver-ips=$NEW_IP,192.168.49.2,127.0.0.1 --apiserver-names=$NEW_IP --extra-config=apiserver.bind-address=0.0.0.0"
echo ""
echo "nohup kubectl proxy --address='0.0.0.0' --port=8080 --accept-hosts='^.*' > proxy.log 2>&1 &"
echo "----------------------------------------"
echo ""

# Step 5: Test connection
echo -e "${YELLOW}Step 5: Testing connection (after running EC2 commands)...${NC}"
read -p "Press Enter after running the EC2 commands above..."

echo "Testing Jenkins to Kubernetes connection..."
if docker exec jenkins kubectl get nodes > /dev/null 2>&1; then
    echo -e "${GREEN}✅ SUCCESS: Jenkins can connect to Kubernetes cluster!${NC}"
    docker exec jenkins kubectl get nodes
else
    echo -e "${RED}❌ FAILED: Connection test failed${NC}"
    echo "Please check:"
    echo "1. EC2 commands were run successfully"
    echo "2. AWS security group allows port 8080 from your IP"
    echo "3. kubectl proxy is running on EC2"
fi

echo ""
echo -e "${GREEN}🎉 Daily restart procedure completed!${NC}"
echo ""
echo -e "${YELLOW}Don't forget to update your AWS security group if needed:${NC}"
echo "- Go to AWS Console → EC2 → Security Groups"
echo "- Update port 8080 rule with new EC2 IP: $NEW_IP"

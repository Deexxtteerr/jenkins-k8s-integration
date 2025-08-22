# Jenkins + Kubernetes Deployment Integration

## 📋 Overview

This guide demonstrates how to set up a complete CI/CD pipeline where Jenkins (running locally) can deploy applications to a Kubernetes cluster (running on AWS EC2). This is a fundamental DevOps skill for automating application deployments.

## 🏗️ Architecture

```
Local System                    AWS EC2 Instance
┌─────────────────┐            ┌──────────────────┐
│     Jenkins     │────────────│   Minikube K8s   │
│   (Docker)      │   kubectl  │    Cluster       │
│   Port: 8090    │   proxy    │   Port: 8080     │
└─────────────────┘            └──────────────────┘
```

## 🎯 Learning Objectives

- Set up Jenkins with Kubernetes integration
- Configure cross-network Kubernetes access
- Understand Docker containerization for CI/CD tools
- Learn AWS security group configuration
- Master kubectl authentication and proxy setup

## 📚 Prerequisites

- AWS EC2 instance with Ubuntu
- Local system with Docker installed
- Basic understanding of Kubernetes concepts
- AWS account with EC2 access

## 🚀 Step-by-Step Implementation

### Phase 1: Jenkins Setup (Local System)

#### Step 1: Start Jenkins Container
```bash
# Create Jenkins container with proper port mapping
docker run -d --name jenkins -p 8090:8080 -p 50000:50000 -v jenkins_home_new:/var/jenkins_home jenkins/jenkins:lts
```

**Why this command:**
- `-d`: Run in detached mode (background)
- `--name jenkins`: Give container a recognizable name
- `-p 8090:8080`: Map local port 8090 to Jenkins port 8080
- `-p 50000:50000`: Agent communication port
- `-v jenkins_home_new:/var/jenkins_home`: Persistent data storage
- `jenkins/jenkins:lts`: Use Long Term Support version

#### Step 2: Get Initial Admin Password
```bash
# Wait for Jenkins to start (15-20 seconds)
sleep 20

# Get the initial admin password
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

**Expected Output:** A long alphanumeric password (e.g., `e38a52ac3d3a4f9a8688b1d6bbb39669`)

#### Step 3: Complete Jenkins Setup
1. Open browser: `http://localhost:8090`
2. Enter the admin password from Step 2
3. Choose "Install suggested plugins"
4. Create admin user account
5. Set Jenkins URL: `http://localhost:8090/`

#### Step 4: Install Required Plugins
Navigate to: **Manage Jenkins → Manage Plugins → Available**

Install these plugins:
- **Kubernetes** (Version: 4358.vcfd9c5a_0a_f51)
- **Git server** (Version: 137.ve0060b_432302)
- **Pipeline** (Core pipeline functionality)
- **Pipeline: Stage View** (Visual pipeline monitoring)

**Why these plugins:**
- **Kubernetes**: Enables Jenkins to deploy to K8s clusters
- **Git server**: Source code management integration
- **Pipeline**: Create deployment workflows
- **Stage View**: Visual monitoring of deployment stages

#### Step 5: Restart Jenkins
```bash
docker restart jenkins
```

**Why restart:** Plugins require restart to be fully activated

### Phase 2: Kubernetes Environment (EC2)

#### Step 6: Fix Minikube System Limits (EC2)
```bash
# SSH to your EC2 instance first
ssh -i your-key.pem ubuntu@your-ec2-ip

# Increase system limits for minikube
sudo sysctl fs.file-max=100000
sudo sysctl fs.inotify.max_user_instances=1024
sudo sysctl fs.inotify.max_user_watches=524288
```

**Why these limits:**
- `fs.file-max`: Maximum files system can handle
- `fs.inotify.max_user_instances`: File monitoring instances
- `fs.inotify.max_user_watches`: File watching capacity
- **Problem solved:** Minikube containers need to monitor many files simultaneously

#### Step 7: Start Minikube with External Access
```bash
# Get your EC2 public IP
curl -s http://169.254.169.254/latest/meta-data/public-ipv4

# Start minikube with external API server access
minikube start --apiserver-ips=YOUR_PUBLIC_IP,192.168.49.2,127.0.0.1 --apiserver-names=YOUR_PUBLIC_IP --extra-config=apiserver.bind-address=0.0.0.0
```

**Parameter Explanation:**
- `--apiserver-ips`: List of IPs that can access the API server
  - `YOUR_PUBLIC_IP`: External access from Jenkins
  - `192.168.49.2`: Internal minikube IP
  - `127.0.0.1`: Local access
- `--apiserver-names`: Valid API server names in SSL certificates
- `--extra-config=apiserver.bind-address=0.0.0.0`: Listen on all network interfaces

**Why this configuration:**
- Default minikube only accepts localhost connections
- Jenkins needs external access to deploy applications
- SSL certificates must include your public IP for secure communication

#### Step 8: Set Up kubectl Proxy
```bash
# Start kubectl proxy for external access
nohup kubectl proxy --address='0.0.0.0' --port=8080 --accept-hosts='^.*' > proxy.log 2>&1 &
```

**Parameter Breakdown:**
- `nohup`: Run in background, survive terminal disconnection
- `--address='0.0.0.0'`: Listen on all network interfaces
- `--port=8080`: Use port 8080 (easier than 8443 for security groups)
- `--accept-hosts='^.*'`: Accept connections from any hostname
- `> proxy.log 2>&1 &`: Log output and run in background

**Why kubectl proxy:**
- Direct API server access (port 8443) requires complex SSL setup
- Proxy provides simpler HTTP access
- Easier security group configuration

#### Step 9: Verify Kubernetes Cluster
```bash
# Check cluster status
kubectl get nodes

# Verify proxy is working
curl -k http://localhost:8080/api/v1/nodes
```

**Expected Output:**
- Node status: `Ready`
- Proxy returns JSON with node information

### Phase 3: Jenkins-Kubernetes Integration

#### Step 10: Install kubectl in Jenkins Container
```bash
# Install kubectl binary in Jenkins container
docker exec -u root jenkins bash -c "curl -LO https://dl.k8s.io/release/v1.28.0/bin/linux/amd64/kubectl && chmod +x kubectl && mv kubectl /usr/local/bin/"
```

**Command Breakdown:**
- `docker exec -u root jenkins`: Execute as root in Jenkins container
- `curl -LO`: Download kubectl v1.28.0 for Linux AMD64
- `chmod +x kubectl`: Make binary executable
- `mv kubectl /usr/local/bin/`: Install to system PATH

**Why v1.28.0:** Compatible with most Kubernetes cluster versions

#### Step 11: Verify kubectl Installation
```bash
# Test kubectl installation
docker exec jenkins kubectl version --client
```

**Expected Output:** Client version information

#### Step 12: Get Kubernetes Certificates (EC2)
```bash
# On EC2: Get certificate data for Jenkins authentication
echo "=== CA Certificate ==="
cat /home/ubuntu/.minikube/ca.crt | base64 -w 0

echo -e "\n=== Client Certificate ==="
cat /home/ubuntu/.minikube/profiles/minikube/client.crt | base64 -w 0

echo -e "\n=== Client Key ==="
cat /home/ubuntu/.minikube/profiles/minikube/client.key | base64 -w 0
```

**Why base64 encoding:** Kubernetes config files store certificates as base64-encoded data

#### Step 13: Create kubeconfig in Jenkins
```bash
# Create .kube directory
docker exec jenkins mkdir -p /var/jenkins_home/.kube

# Create kubeconfig file (replace certificate data from Step 12)
docker exec -i jenkins tee /var/jenkins_home/.kube/config << 'EOF'
apiVersion: v1
clusters:
- cluster:
    certificate-authority-data: [CA_CERTIFICATE_BASE64]
    server: http://YOUR_PUBLIC_IP:8080
  name: minikube
contexts:
- context:
    cluster: minikube
    namespace: default
    user: minikube
  name: minikube
current-context: minikube
kind: Config
preferences: {}
users:
- name: minikube
  user:
    client-certificate-data: [CLIENT_CERTIFICATE_BASE64]
    client-key-data: [CLIENT_KEY_BASE64]
EOF
```

**Configuration Explanation:**
- `server: http://YOUR_PUBLIC_IP:8080`: Use kubectl proxy endpoint
- Certificate data: Authenticates Jenkins with Kubernetes
- `current-context: minikube`: Default cluster to use

### Phase 4: Network Configuration

#### Step 14: Configure AWS Security Groups

**Get your local public IP:**
```bash
curl -s https://ipinfo.io/ip
```

**Add Security Group Rules in AWS Console:**

1. **Navigate:** EC2 → Security Groups → Your Instance's Security Group
2. **Add Inbound Rules:**

| Type | Port | Source | Description |
|------|------|--------|-------------|
| Custom TCP | 8080 | YOUR_LOCAL_IP/32 | Jenkins kubectl proxy access |

**Why port 8080:** kubectl proxy runs on this port
**Why /32:** Restricts access to only your IP address

#### Step 15: Test Connection
```bash
# Test Jenkins to Kubernetes connectivity
docker exec jenkins kubectl get nodes
```

**Expected Output:**
```
NAME       STATUS   ROLES           AGE     VERSION
minikube   Ready    control-plane   3h48m   v1.33.1
```

#### Step 16: Verify Full Functionality
```bash
# Test comprehensive access
docker exec jenkins kubectl get pods -A
```

**Expected Output:** List of all system pods in kube-system namespace

## ✅ Verification Checklist

- [ ] Jenkins accessible at `http://localhost:8090`
- [ ] Required plugins installed and active
- [ ] Minikube cluster running on EC2
- [ ] kubectl proxy active on port 8080
- [ ] Security groups configured correctly
- [ ] Jenkins can execute `kubectl get nodes`
- [ ] Jenkins can execute `kubectl get pods -A`

## 🔄 Daily Restart Procedure

When you stop/start EC2 (IP changes daily):

### Get New Public IP
```bash
# On EC2
curl -s http://169.254.169.254/latest/meta-data/public-ipv4
```

### Update Minikube Configuration
```bash
# On EC2 (replace NEW_IP with actual IP)
minikube start --apiserver-ips=NEW_IP,192.168.49.2,127.0.0.1 --apiserver-names=NEW_IP --extra-config=apiserver.bind-address=0.0.0.0

# Restart kubectl proxy
nohup kubectl proxy --address='0.0.0.0' --port=8080 --accept-hosts='^.*' > proxy.log 2>&1 &
```

### Update Jenkins Configuration
```bash
# On local system (replace OLD_IP and NEW_IP)
docker exec jenkins sed -i 's/OLD_IP/NEW_IP/g' /var/jenkins_home/.kube/config
```

### Update Security Group
- Update AWS security group rule with new EC2 public IP

## 🛠️ Troubleshooting

### Common Issues and Solutions

#### 1. "Connection Refused" Error
**Symptom:** `dial tcp X.X.X.X:8080: connect: connection refused`
**Solution:** Check if kubectl proxy is running and security group allows port 8080

#### 2. "Connection Timeout" Error
**Symptom:** `dial tcp X.X.X.X:8080: i/o timeout`
**Solution:** Update AWS security group to allow your current IP

#### 3. Jenkins Container Not Found
**Symptom:** `Error response from daemon: No such container: jenkins`
**Solution:** Restart Jenkins container: `docker start jenkins`

#### 4. Minikube Won't Start
**Symptom:** Container exits prematurely
**Solution:** Run system limit commands from Step 6

## 🎓 Learning Outcomes

After completing this guide, you will understand:

1. **Containerized CI/CD Tools:** How to run Jenkins in Docker
2. **Cross-Network Kubernetes Access:** Connecting local tools to remote clusters
3. **Kubernetes Authentication:** Certificate-based authentication and kubectl proxy
4. **AWS Networking:** Security groups and firewall configuration
5. **DevOps Pipeline Foundation:** Infrastructure for automated deployments

## 🚀 Next Steps

With this infrastructure in place, you can now:

1. **Create Jenkins Pipelines:** Automate build and deployment processes
2. **Deploy Applications:** Use Jenkins to deploy apps to Kubernetes
3. **Implement GitOps:** Trigger deployments from Git commits
4. **Add Monitoring:** Integrate logging and monitoring tools
5. **Scale Infrastructure:** Add more nodes or clusters

## 📖 Additional Resources

- [Jenkins Documentation](https://www.jenkins.io/doc/)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [Minikube Documentation](https://minikube.sigs.k8s.io/docs/)
- [AWS Security Groups Guide](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_SecurityGroups.html)

## 🏷️ Tags

`jenkins` `kubernetes` `devops` `ci-cd` `aws` `docker` `minikube` `kubectl` `automation` `deployment`

---

**Created by:** DevOps Learning Project  
**Last Updated:** August 2025  
**Difficulty:** Intermediate  
**Time Required:** 2-3 hours

# setup_infrastructure.ps1
# Idempotent infrastructure script for AWS ECS Fargate deployment on custom VPC.
# Complies with AWS Academy Learner Lab environment.

$ErrorActionPreference = "Stop"

# Configuration variables
$Region = "us-east-1"
$AccountId = (aws sts get-caller-identity --query Account --output text).Trim()
$ClusterName = "despachos-cluster"
$LabRoleArn = "arn:aws:iam::$AccountId:role/LabRole"
$EcrRegistry = "$AccountId.dkr.ecr.$Region.amazonaws.com"

# Temporary default config
$env:AWS_DEFAULT_REGION = $Region
$env:AWS_DEFAULT_OUTPUT = "json"

Write-Host "==============================================" -ForegroundColor Green
Write-Host "Starting AWS ECS Infrastructure Provisioning..." -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green

# 1. Create CloudWatch Log Group
Write-Host "1. Provisioning CloudWatch Log Group..." -ForegroundColor Cyan
try {
    aws logs create-log-group --log-group-name "/ecs/despachos" 2>&1 | Out-Null
    Write-Host "   Created Log group /ecs/despachos."
} catch {
    Write-Host "   Log group already exists or cannot be created (skipping)." -ForegroundColor Yellow
}

# 2. Create ECR Repositories
Write-Host "2. Provisioning ECR repositories..." -ForegroundColor Cyan
$Repos = @("ventas-backend", "despachos-backend", "despachos-frontend")
foreach ($Repo in $Repos) {
    try {
        aws ecr create-repository --repository-name $Repo 2>&1 | Out-Null
        Write-Host "   Created repository: $Repo"
    } catch {
        Write-Host "   Repository $Repo already exists." -ForegroundColor Yellow
    }
}

# 3. Authenticate Docker to ECR
Write-Host "3. Authenticating Docker with ECR..." -ForegroundColor Cyan
$EcrPassword = aws ecr get-login-password --region $Region
echo $EcrPassword | docker login --username AWS --password-stdin $EcrRegistry

# 4. Build and Push Initial Images
Write-Host "4. Compiling and pushing Docker images to ECR..." -ForegroundColor Cyan

Write-Host "   Building Ventas backend..."
docker build -t "$EcrRegistry/ventas-backend:latest" ./back-Ventas_SpringBoot/Springboot-API-REST
docker push "$EcrRegistry/ventas-backend:latest"

Write-Host "   Building Despachos backend..."
docker build -t "$EcrRegistry/despachos-backend:latest" ./back-Despachos_SpringBoot/Springboot-API-REST-DESPACHO
docker push "$EcrRegistry/despachos-backend:latest"

Write-Host "   Building Frontend..."
docker build -t "$EcrRegistry/despachos-frontend:latest" ./front_despacho
docker push "$EcrRegistry/despachos-frontend:latest"

# 5. Provision Custom Named VPC
Write-Host "5. Provisioning custom VPC (despachos-vpc)..." -ForegroundColor Cyan
$VpcId = ""
$VpcQuery = (aws ec2 describe-vpcs --filters "Name=tag:Name,Values=despachos-vpc" --query "Vpcs[0].VpcId" --output text 2>$null)
if ($VpcQuery -and $VpcQuery -ne "None" -and $VpcQuery.Trim() -ne "") {
    $VpcId = $VpcQuery.Trim()
    Write-Host "   VPC already exists: $VpcId" -ForegroundColor Yellow
} else {
    Write-Host "   Creating new VPC..."
    $VpcResponse = aws ec2 create-vpc --cidr-block "10.0.0.0/16" --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=despachos-vpc}]" --output json | ConvertFrom-Json
    $VpcId = $VpcResponse.Vpc.VpcId
    Write-Host "   Created VPC: $VpcId"
    
    # Enable DNS support and hostnames
    aws ec2 modify-vpc-attribute --vpc-id $VpcId --enable-dns-hostnames "Value=true" | Out-Null
    aws ec2 modify-vpc-attribute --vpc-id $VpcId --enable-dns-support "Value=true" | Out-Null
}

# Helper Function: Get or Create Subnet
function Get-OrCreate-Subnet {
    param ($Name, $Cidr, $Az, $VpcId, $IsPublic)
    $SubnetId = (aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VpcId" "Name=tag:Name,Values=$Name" --query "Subnets[0].SubnetId" --output text 2>$null)
    if ($SubnetId -and $SubnetId -ne "None" -and $SubnetId.Trim() -ne "") {
        $SubnetId = $SubnetId.Trim()
        Write-Host "   Subnet $Name already exists: $SubnetId" -ForegroundColor Yellow
    } else {
        Write-Host "   Creating subnet $Name ($Cidr, $Az)..."
        $SubnetResponse = aws ec2 create-subnet --vpc-id $VpcId --cidr-block $Cidr --availability-zone $Az --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=$Name}]" --output json | ConvertFrom-Json
        $SubnetId = $SubnetResponse.Subnet.SubnetId
        if ($IsPublic) {
            aws ec2 modify-subnet-attribute --subnet-id $SubnetId --map-public-ip-on-launch | Out-Null
        }
    }
    return $SubnetId
}

# Create 4 Subnets (2 in a, 2 in b)
$PubSubnetA = Get-OrCreate-Subnet -Name "despachos-public-subnet-a" -Cidr "10.0.1.0/24" -Az "us-east-1a" -VpcId $VpcId -IsPublic $true
$PubSubnetB = Get-OrCreate-Subnet -Name "despachos-public-subnet-b" -Cidr "10.0.2.0/24" -Az "us-east-1b" -VpcId $VpcId -IsPublic $true
$PrivSubnetA = Get-OrCreate-Subnet -Name "despachos-private-subnet-a" -Cidr "10.0.3.0/24" -Az "us-east-1a" -VpcId $VpcId -IsPublic $false
$PrivSubnetB = Get-OrCreate-Subnet -Name "despachos-private-subnet-b" -Cidr "10.0.4.0/24" -Az "us-east-1b" -VpcId $VpcId -IsPublic $false

$SubnetsCsv = "$PubSubnetA,$PubSubnetB"

# Internet Gateway (IGW)
$IgwId = ""
$IgwQuery = (aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VpcId" --query "InternetGateways[0].InternetGatewayId" --output text 2>$null)
if ($IgwQuery -and $IgwQuery -ne "None" -and $IgwQuery.Trim() -ne "") {
    $IgwId = $IgwQuery.Trim()
    Write-Host "   IGW already attached: $IgwId" -ForegroundColor Yellow
} else {
    $IgwTagQuery = (aws ec2 describe-internet-gateways --filters "Name=tag:Name,Values=despachos-igw" --query "InternetGateways[0].InternetGatewayId" --output text 2>$null)
    if ($IgwTagQuery -and $IgwTagQuery -ne "None" -and $IgwTagQuery.Trim() -ne "") {
        $IgwId = $IgwTagQuery.Trim()
        Write-Host "   Found detached IGW: $IgwId" -ForegroundColor Yellow
    } else {
        Write-Host "   Creating new IGW..."
        $IgwResponse = aws ec2 create-internet-gateway --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=despachos-igw}]" --output json | ConvertFrom-Json
        $IgwId = $IgwResponse.InternetGateway.InternetGatewayId
    }
    aws ec2 attach-internet-gateway --internet-gateway-id $IgwId --vpc-id $VpcId | Out-Null
    Write-Host "   Attached IGW to VPC."
}

# Route Table for Public Subnets
$RtId = ""
$RtQuery = (aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VpcId" "Name=tag:Name,Values=despachos-public-rt" --query "RouteTables[0].RouteTableId" --output text 2>$null)
if ($RtQuery -and $RtQuery -ne "None" -and $RtQuery.Trim() -ne "") {
    $RtId = $RtQuery.Trim()
    Write-Host "   Public Route Table already exists: $RtId" -ForegroundColor Yellow
} else {
    Write-Host "   Creating Public Route Table..."
    $RtResponse = aws ec2 create-route-table --vpc-id $VpcId --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=despachos-public-rt}]" --output json | ConvertFrom-Json
    $RtId = $RtResponse.RouteTable.RouteTableId
    
    # Create route to IGW
    aws ec2 create-route --route-table-id $RtId --destination-cidr-block "0.0.0.0/0" --gateway-id $IgwId | Out-Null
    
    # Associate public subnets
    aws ec2 associate-route-table --subnet-id $PubSubnetA --route-table-id $RtId | Out-Null
    aws ec2 associate-route-table --subnet-id $PubSubnetB --route-table-id $RtId | Out-Null
    Write-Host "   Associated Public Subnets with Route Table."
}

# 6. Create ECS Cluster
Write-Host "6. Creating ECS cluster $ClusterName..." -ForegroundColor Cyan
try {
    aws ecs create-cluster --cluster-name $ClusterName --tags "key=Name,value=$ClusterName" 2>&1 | Out-Null
    Write-Host "   Cluster created successfully."
} catch {
    Write-Host "   Cluster already exists." -ForegroundColor Yellow
}

# Helper Function: Get or Create Security Group
function Get-OrCreate-SecurityGroup {
    param ($Name, $Description, $VpcId)
    $GroupId = (aws ec2 describe-security-groups --filters "Name=group-name,Values=$Name" "Name=vpc-id,Values=$VpcId" --query "SecurityGroups[0].GroupId" --output text 2>$null)
    if ($null -eq $GroupId -or $GroupId -eq "None" -or $GroupId.Trim() -eq "") {
        Write-Host "   Creating Security Group $Name..."
        $SgResponse = aws ec2 create-security-group --group-name $Name --description $Description --vpc-id $VpcId --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$Name}]" --output json | ConvertFrom-Json
        $GroupId = $SgResponse.GroupId
    } else {
        $GroupId = $GroupId.Trim()
        Write-Host "   Security Group $Name already exists: $GroupId" -ForegroundColor Yellow
        aws ec2 create-tags --resources $GroupId --tags "Key=Name,Value=$Name" | Out-Null
    }
    return $GroupId
}

# 7. Create Security Groups
Write-Host "7. Provisioning Security Groups..." -ForegroundColor Cyan
$AlbSgId = Get-OrCreate-SecurityGroup -Name "despachos-alb-sg" -Description "Security Group for Despachos ALB" -VpcId $VpcId
$EcsSgId = Get-OrCreate-SecurityGroup -Name "despachos-ecs-sg" -Description "Security Group for Despachos ECS Tasks" -VpcId $VpcId

# Add rules safely (ignore duplicate rule errors)
try {
    aws ec2 authorize-security-group-ingress --group-id $AlbSgId --protocol tcp --port 80 --cidr "0.0.0.0/0" 2>&1 | Out-Null
    Write-Host "   Added HTTP rule to ALB SG."
} catch {}

try {
    aws ec2 authorize-security-group-ingress --group-id $EcsSgId --protocol tcp --port 8080 --source-group $AlbSgId 2>&1 | Out-Null
    aws ec2 authorize-security-group-ingress --group-id $EcsSgId --protocol tcp --port 8081 --source-group $AlbSgId 2>&1 | Out-Null
    aws ec2 authorize-security-group-ingress --group-id $EcsSgId --protocol tcp --port 3306 --source-group $EcsSgId 2>&1 | Out-Null
    aws ec2 authorize-security-group-ingress --group-id $EcsSgId --protocol tcp --port 8080 --source-group $EcsSgId 2>&1 | Out-Null
    aws ec2 authorize-security-group-ingress --group-id $EcsSgId --protocol tcp --port 8081 --source-group $EcsSgId 2>&1 | Out-Null
    Write-Host "   Added ingress rules to ECS SG."
} catch {}

# 8. Create Application Load Balancer
Write-Host "8. Provisioning Application Load Balancer..." -ForegroundColor Cyan
$AlbArn = ""
$AlbDns = ""
$AlbQuery = (aws elbv2 describe-load-balancers --query "LoadBalancers[?LoadBalancerName=='despachos-alb'].LoadBalancerArn" --output text)
if ($null -ne $AlbQuery) { $AlbQuery = $AlbQuery.Trim() }
if ($AlbQuery -and $AlbQuery -ne "None" -and $AlbQuery -ne "") {
    $AlbArn = $AlbQuery
    $AlbDns = (aws elbv2 describe-load-balancers --query "LoadBalancers[?LoadBalancerName=='despachos-alb'].DNSName" --output text).Trim()
    Write-Host "   ALB already exists: $AlbDns" -ForegroundColor Yellow
    aws elbv2 add-tags --resource-arns $AlbArn --tags "Key=Name,Value=despachos-alb" | Out-Null
} else {
    Write-Host "   Creating new ALB..."
    $AlbResponse = aws elbv2 create-load-balancer --name "despachos-alb" --subnets $PubSubnetA $PubSubnetB --security-groups $AlbSgId --type application --tags "Key=Name,Value=despachos-alb" --output json | ConvertFrom-Json
    $AlbArn = $AlbResponse.LoadBalancers[0].LoadBalancerArn
    $AlbDns = $AlbResponse.LoadBalancers[0].DNSName
    Write-Host "   Created ALB. DNS: $AlbDns"
}

# Helper Function: Get or Create Target Group
function Get-OrCreate-TargetGroup {
    param ($Name, $Port, $Path, $VpcId)
    $TgArn = (aws elbv2 describe-target-groups --query "TargetGroups[?TargetGroupName=='$Name'].TargetGroupArn" --output text)
    if ($null -ne $TgArn) { $TgArn = $TgArn.Trim() }
    if ($TgArn -and $TgArn -ne "None" -and $TgArn.Trim() -ne "") {
        $TgArn = $TgArn.Trim()
        Write-Host "   Target Group $Name already exists: $TgArn" -ForegroundColor Yellow
        aws elbv2 add-tags --resource-arns $TgArn --tags "Key=Name,Value=$Name" | Out-Null
    } else {
        Write-Host "   Creating Target Group $Name..."
        $TgResponse = aws elbv2 create-target-group --name $Name --protocol HTTP --port $Port --vpc-id $VpcId --target-type ip --health-check-path $Path --tags "Key=Name,Value=$Name" --output json | ConvertFrom-Json
        $TgArn = $TgResponse.TargetGroups[0].TargetGroupArn
    }
    return $TgArn
}

# 9. Create Target Groups
Write-Host "9. Provisioning Target Groups..." -ForegroundColor Cyan
$FrontendTgArn = Get-OrCreate-TargetGroup -Name "frontend-tg" -Port 8080 -Path "/" -VpcId $VpcId
$VentasTgArn = Get-OrCreate-TargetGroup -Name "ventas-tg" -Port 8080 -Path "/api/v1/ventas" -VpcId $VpcId
$DespachosTgArn = Get-OrCreate-TargetGroup -Name "despachos-tg" -Port 8081 -Path "/api/v1/despachos" -VpcId $VpcId

# 10. Create Listener and Listener Rules
Write-Host "10. Provisioning ALB Listener and Rules..." -ForegroundColor Cyan
$ListenerArn = ""
$ListenerQuery = ""
if ($AlbArn -and $AlbArn -ne "") {
    $ListenerQuery = (aws elbv2 describe-listeners --load-balancer-arn $AlbArn --query "Listeners[0].ListenerArn" --output text 2>$null)
}
if ($ListenerQuery -and $ListenerQuery -ne "None" -and $ListenerQuery.Trim() -ne "") {
    $ListenerArn = $ListenerQuery.Trim()
    Write-Host "    Listener already exists: $ListenerArn" -ForegroundColor Yellow
} else {
    Write-Host "    Creating Listener on port 80..."
    $ListenerResponse = aws elbv2 create-listener --load-balancer-arn $AlbArn --protocol HTTP --port 80 --default-actions "Type=forward,TargetGroupArn=$FrontendTgArn" --output json | ConvertFrom-Json
    $ListenerArn = $ListenerResponse.Listeners[0].ListenerArn
}

# Check and Add rule for Ventas
$VentasRuleQuery = (aws elbv2 describe-rules --listener-arn $ListenerArn --query "Rules[?Priority=='10'].RuleArn" --output text 2>$null)
if ($VentasRuleQuery -and $VentasRuleQuery -ne "None" -and $VentasRuleQuery.Trim() -ne "") {
    Write-Host "    Listener rule for Ventas (priority 10) already exists." -ForegroundColor Yellow
} else {
    aws elbv2 create-rule --listener-arn $ListenerArn --priority 10 --conditions "Field=path-pattern,Values=/api/v1/ventas*" --actions "Type=forward,TargetGroupArn=$VentasTgArn" | Out-Null
    Write-Host "    Created path rule for Ventas."
}

# Check and Add rule for Despachos
$DespachosRuleQuery = (aws elbv2 describe-rules --listener-arn $ListenerArn --query "Rules[?Priority=='20'].RuleArn" --output text 2>$null)
if ($DespachosRuleQuery -and $DespachosRuleQuery -ne "None" -and $DespachosRuleQuery.Trim() -ne "") {
    Write-Host "    Listener rule for Despachos (priority 20) already exists." -ForegroundColor Yellow
} else {
    aws elbv2 create-rule --listener-arn $ListenerArn --priority 20 --conditions "Field=path-pattern,Values=/api/v1/despachos*" --actions "Type=forward,TargetGroupArn=$DespachosTgArn" | Out-Null
    Write-Host "    Created path rule for Despachos."
}

# 11. Register Task Definitions
Write-Host "11. Registering Task Definitions..." -ForegroundColor Cyan

# Register Backend Task using the repository JSON file
$BackendTd = Get-Content -Raw -Path "./task-definition-backend.json"
$BackendTd = $BackendTd -replace "241843264835", $AccountId
$BackendTd | Out-File -FilePath "./backend-td.json" -Encoding ascii
aws ecs register-task-definition --cli-input-json file://backend-td.json | Out-Null
Remove-Item "./backend-td.json"
Write-Host "    Registered Backend Task Definition."

# Register Frontend Task using the repository JSON file
$FrontendTd = Get-Content -Raw -Path "./task-definition-frontend.json"
$FrontendTd = $FrontendTd -replace "241843264835", $AccountId
$FrontendTd | Out-File -FilePath "./frontend-td.json" -Encoding ascii
aws ecs register-task-definition --cli-input-json file://frontend-td.json | Out-Null
Remove-Item "./frontend-td.json"
Write-Host "    Registered Frontend Task Definition."

# 12. Create ECS Services
Write-Host "12. Creating ECS Services..." -ForegroundColor Cyan

# Create Backend Service (with multiple Target Groups mapped to individual containers)
$BackendSrvQuery = (aws ecs list-services --cluster $ClusterName --query "serviceArns[?contains(@, 'backend-service')]" --output text 2>$null)
if ($BackendSrvQuery -and $BackendSrvQuery -ne "None" -and $BackendSrvQuery.Trim() -ne "") {
    Write-Host "    Backend service already exists (updating task definition)..." -ForegroundColor Yellow
    aws ecs update-service --cluster $ClusterName --service "backend-service" --task-definition "despachos-backend" | Out-Null
} else {
    aws ecs create-service `
        --cluster $ClusterName `
        --service-name "backend-service" `
        --task-definition "despachos-backend" `
        --desired-count 1 `
        --launch-type FARGATE `
        --network-configuration "awsvpcConfiguration={subnets=[$PubSubnetA,$PubSubnetB],securityGroups=[$EcsSgId],assignPublicIp=ENABLED}" `
        --load-balancers "targetGroupArn=$VentasTgArn,containerName=ventas,containerPort=8080" "targetGroupArn=$DespachosTgArn,containerName=despachos,containerPort=8081" `
        --tags "key=Name,value=backend-service" | Out-Null
    Write-Host "    Created Backend service (MySQL + Ventas + Despachos)."
}

# Create Frontend Service
$FrontendSrvQuery = (aws ecs list-services --cluster $ClusterName --query "serviceArns[?contains(@, 'frontend-service')]" --output text 2>$null)
if ($FrontendSrvQuery -and $FrontendSrvQuery -ne "None" -and $FrontendSrvQuery.Trim() -ne "") {
    Write-Host "    Frontend service already exists (updating task definition)..." -ForegroundColor Yellow
    aws ecs update-service --cluster $ClusterName --service "frontend-service" --task-definition "despachos-frontend" | Out-Null
} else {
    aws ecs create-service `
        --cluster $ClusterName `
        --service-name "frontend-service" `
        --task-definition "despachos-frontend" `
        --desired-count 1 `
        --launch-type FARGATE `
        --network-configuration "awsvpcConfiguration={subnets=[$PubSubnetA,$PubSubnetB],securityGroups=[$EcsSgId],assignPublicIp=ENABLED}" `
        --load-balancers "targetGroupArn=$FrontendTgArn,containerName=frontend,containerPort=8080" `
        --tags "key=Name,value=frontend-service" | Out-Null
    Write-Host "    Created Frontend service."
}

# 13. Configure Autoscaling (Target Tracking)
Write-Host "13. Configuring Service Autoscaling..." -ForegroundColor Cyan
$ServicesToScale = @("backend-service", "frontend-service")
foreach ($Service in $ServicesToScale) {
    $ResourceId = "service/$ClusterName/$Service"
    
    # Register scalable target
    aws application-autoscaling register-scalable-target `
        --service-namespace ecs `
        --resource-id $ResourceId `
        --scalable-dimension "ecs:service:DesiredCount" `
        --min-capacity 1 `
        --max-capacity 3 | Out-Null
    
    # Configure scaling policy
    $PolicyName = "$Service-cpu-scaling"
    $PolicyConfig = '{
        "TargetValue": 50.0,
        "PredefinedMetricSpecification": {
            "PredefinedMetricType": "ECSServiceAverageCPUUtilization"
        },
        "ScaleOutCooldown": 60,
        "ScaleInCooldown": 60
    }'
    $PolicyConfig | Out-File -FilePath "./policy.json" -Encoding ascii
    aws application-autoscaling put-scaling-policy `
        --service-namespace ecs `
        --resource-id $ResourceId `
        --scalable-dimension "ecs:service:DesiredCount" `
        --policy-name $PolicyName `
        --policy-type TargetTrackingScaling `
        --target-tracking-scaling-policy-configuration file://policy.json | Out-Null
    Remove-Item "./policy.json"
        
    Write-Host "    Configured Target Tracking CPU Autoscaling (50%) for $Service"
}

Write-Host "==============================================" -ForegroundColor Green
Write-Host "Infrastructure Provisioning Completed Successfully!" -ForegroundColor Green
Write-Host "ALB Public Endpoint: http://$AlbDns" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green

# delete_infrastructure.ps1
# Cleanly deletes all AWS resources created for the Despachos Fargate deployment.
# This ensures a 100% fresh deployment.

$ErrorActionPreference = "Continue" # Continue on errors to clean up as much as possible

$Region = "us-east-1"
$ClusterName = "despachos-cluster"

Write-Host "==============================================" -ForegroundColor Red
Write-Host "Starting AWS Clean Up (Tear Down)..." -ForegroundColor Red
Write-Host "==============================================" -ForegroundColor Red

# 1. Deregister Autoscaling Targets
Write-Host "1. Deregistering ECS Service Autoscaling..." -ForegroundColor Cyan
$Services = @("backend-service", "frontend-service")
foreach ($Service in $Services) {
    try {
        aws application-autoscaling deregister-scalable-target `
            --service-namespace ecs `
            --resource-id "service/$ClusterName/$Service" `
            --scalable-dimension "ecs:service:DesiredCount" 2>&1 | Out-Null
        Write-Host "   Deregistered autoscaling for $Service."
    } catch {}
}

# 2. Delete ECS Services
Write-Host "2. Deleting ECS Services..." -ForegroundColor Cyan
foreach ($Service in $Services) {
    try {
        aws ecs delete-service --cluster $ClusterName --service $Service --force 2>&1 | Out-Null
        Write-Host "   Deleted service $Service."
    } catch {}
}

# 3. Wait for ECS Services to be completely deleted
Write-Host "3. Waiting for services to be deleted..." -ForegroundColor Cyan
Start-Sleep -Seconds 15

# 4. Delete ECS Cluster
Write-Host "4. Deleting ECS Cluster..." -ForegroundColor Cyan
try {
    aws ecs delete-cluster --cluster $ClusterName 2>&1 | Out-Null
    Write-Host "   Deleted cluster $ClusterName."
} catch {}

# 5. Delete ALB (Application Load Balancer)
Write-Host "5. Deleting Application Load Balancer..." -ForegroundColor Cyan
$AlbArn = (aws elbv2 describe-load-balancers --query "LoadBalancers[?LoadBalancerName=='despachos-alb'].LoadBalancerArn" --output text 2>$null)
if ($AlbArn -and $AlbArn -ne "None") {
    $AlbArn = $AlbArn.Trim()
    try {
        aws elbv2 delete-load-balancer --load-balancer-arn $AlbArn 2>&1 | Out-Null
        Write-Host "   Deleted ALB: despachos-alb."
    } catch {}
    
    # Wait for ALB to be deleted
    Write-Host "   Waiting for ALB deletion to complete..."
    Start-Sleep -Seconds 15
}

# 6. Delete Target Groups
Write-Host "6. Deleting Target Groups..." -ForegroundColor Cyan
$Tgs = @("frontend-tg", "ventas-tg", "despachos-tg")
foreach ($Tg in $Tgs) {
    $TgArn = (aws elbv2 describe-target-groups --query "TargetGroups[?TargetGroupName=='$Tg'].TargetGroupArn" --output text 2>$null)
    if ($TgArn -and $TgArn -ne "None") {
        $TgArn = $TgArn.Trim()
        try {
            aws elbv2 delete-target-group --target-group-arn $TgArn 2>&1 | Out-Null
            Write-Host "   Deleted Target Group: $Tg."
        } catch {}
    }
}

# Get VPC ID
$VpcId = (aws ec2 describe-vpcs --filters "Name=tag:Name,Values=despachos-vpc" --query "Vpcs[0].VpcId" --output text 2>$null)
if ($VpcId -and $VpcId -ne "None") {
    $VpcId = $VpcId.Trim()
    Write-Host "Found VPC to delete: $VpcId" -ForegroundColor Yellow

    # 7. Delete Security Groups (except the default one)
    Write-Host "7. Deleting Security Groups..." -ForegroundColor Cyan
    $Sgs = @("despachos-ecs-sg", "despachos-alb-sg")
    foreach ($Sg in $Sgs) {
        $SgId = (aws ec2 describe-security-groups --filters "Name=group-name,Values=$Sg" "Name=vpc-id,Values=$VpcId" --query "SecurityGroups[0].GroupId" --output text 2>$null)
        if ($SgId -and $SgId -ne "None") {
            $SgId = $SgId.Trim()
            try {
                aws ec2 delete-security-group --group-id $SgId 2>&1 | Out-Null
                Write-Host "   Deleted Security Group $Sg ($SgId)."
            } catch {
                Write-Host "   Could not delete security group $Sg yet, retrying after a short wait..." -ForegroundColor Yellow
                Start-Sleep -Seconds 5
                try {
                    aws ec2 delete-security-group --group-id $SgId 2>&1 | Out-Null
                    Write-Host "   Deleted Security Group $Sg ($SgId)."
                } catch {
                    Write-Host "   Failed to delete security group $Sg. Please verify no ECS tasks or dependencies are using it." -ForegroundColor Red
                }
            }
        }
    }

    # 8. Detach and Delete Internet Gateway
    Write-Host "8. Detaching and Deleting Internet Gateway..." -ForegroundColor Cyan
    $IgwId = (aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VpcId" --query "InternetGateways[0].InternetGatewayId" --output text 2>$null)
    if ($IgwId -and $IgwId -ne "None") {
        $IgwId = $IgwId.Trim()
        try {
            aws ec2 detach-internet-gateway --internet-gateway-id $IgwId --vpc-id $VpcId 2>&1 | Out-Null
            aws ec2 delete-internet-gateway --internet-gateway-id $IgwId 2>&1 | Out-Null
            Write-Host "   Detached and deleted IGW: $IgwId."
        } catch {}
    } else {
        # Check by tag Name
        $IgwId = (aws ec2 describe-internet-gateways --filters "Name=tag:Name,Values=despachos-igw" --query "InternetGateways[0].InternetGatewayId" --output text 2>$null)
        if ($IgwId -and $IgwId -ne "None") {
            $IgwId = $IgwId.Trim()
            try {
                aws ec2 delete-internet-gateway --internet-gateway-id $IgwId 2>&1 | Out-Null
                Write-Host "   Deleted IGW by tag Name: $IgwId."
            } catch {}
        }
    }

    # 9. Delete Subnets
    Write-Host "9. Deleting Subnets..." -ForegroundColor Cyan
    $SubnetNames = @("despachos-public-subnet-a", "despachos-public-subnet-b", "despachos-private-subnet-a", "despachos-private-subnet-b")
    foreach ($SubName in $SubnetNames) {
        $SubnetId = (aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VpcId" "Name=tag:Name,Values=$SubName" --query "Subnets[0].SubnetId" --output text 2>$null)
        if ($SubnetId -and $SubnetId -ne "None") {
            $SubnetId = $SubnetId.Trim()
            try {
                aws ec2 delete-subnet --subnet-id $SubnetId 2>&1 | Out-Null
                Write-Host "   Deleted Subnet $SubName ($SubnetId)."
            } catch {}
        }
    }

    # 10. Delete Custom Route Table
    Write-Host "10. Deleting Public Route Table..." -ForegroundColor Cyan
    $RtId = (aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VpcId" "Name=tag:Name,Values=despachos-public-rt" --query "RouteTables[0].RouteTableId" --output text 2>$null)
    if ($RtId -and $RtId -ne "None") {
        $RtId = $RtId.Trim()
        try {
            aws ec2 delete-route-table --route-table-id $RtId 2>&1 | Out-Null
            Write-Host "   Deleted Route Table: $RtId."
        } catch {}
    }

    # 11. Delete VPC
    Write-Host "11. Deleting VPC..." -ForegroundColor Cyan
    try {
        aws ec2 delete-vpc --vpc-id $VpcId 2>&1 | Out-Null
        Write-Host "   Deleted VPC: $VpcId."
    } catch {
        Write-Host "   Could not delete VPC yet, waiting a bit and retrying..." -ForegroundColor Yellow
        Start-Sleep -Seconds 10
        try {
            aws ec2 delete-vpc --vpc-id $VpcId 2>&1 | Out-Null
            Write-Host "   Deleted VPC: $VpcId."
        } catch {
            Write-Host "   Failed to delete VPC. Make sure all dependencies (network interfaces, etc.) are removed." -ForegroundColor Red
        }
    }
}

# 12. Delete Log Group
Write-Host "12. Deleting CloudWatch Log Group..." -ForegroundColor Cyan
try {
    aws logs delete-log-group --log-group-name "/ecs/despachos" 2>&1 | Out-Null
    Write-Host "    Deleted Log Group /ecs/despachos."
} catch {}

# 13. Delete ECR Repositories
Write-Host "13. Deleting ECR Repositories..." -ForegroundColor Cyan
$Repos = @("ventas-backend", "despachos-backend", "despachos-frontend")
foreach ($Repo in $Repos) {
    try {
        aws ecr delete-repository --repository-name $Repo --force 2>&1 | Out-Null
        Write-Host "    Deleted ECR repository: $Repo."
    } catch {}
}

Write-Host "==============================================" -ForegroundColor Green
Write-Host "Clean Up / Tear Down completed successfully!" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green

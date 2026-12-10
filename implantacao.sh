#!/bin/bash
# Script de implantacao da API de estoque de pastilhas (DDA) na AWS
# Executado no AWS CloudShell (us-east-1) dentro do AWS Academy Learner Lab.
# Arquitetura: API Gateway (HTTP API) -> AWS Lambda (Node.js 20, na VPC) -> Amazon RDS (MySQL)
# Obs.: nenhuma senha fica neste arquivo. A senha do banco e gerada na hora.

set -e
REGIAO=us-east-1

# 1) Rede: VPC padrao e security groups
VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)

SG_LAMBDA=$(aws ec2 create-security-group --group-name lambda-estoque \
  --description 'Lambda da API de estoque' --vpc-id $VPC --query GroupId --output text)

SG_RDS=$(aws ec2 create-security-group --group-name rds-estoque \
  --description 'Banco MySQL do estoque' --vpc-id $VPC --query GroupId --output text)

# O banco so aceita conexao na porta 3306 vinda do security group da Lambda
aws ec2 authorize-security-group-ingress --group-id $SG_RDS \
  --protocol tcp --port 3306 --source-group $SG_LAMBDA

# 2) Banco de dados: RDS MySQL privado
DB_PASS=$(openssl rand -base64 30 | tr -dc 'A-Za-z0-9' | head -c 20)
umask 077; echo "$DB_PASS" > ~/.senha-rds

aws rds create-db-instance --db-instance-identifier estoque-db \
  --engine mysql --db-instance-class db.t3.micro \
  --allocated-storage 20 --storage-type gp2 \
  --master-username admin --master-user-password "$DB_PASS" \
  --db-name estoque --vpc-security-group-ids $SG_RDS \
  --no-publicly-accessible --no-multi-az --backup-retention-period 1

# 3) Empacotar o back-end (index.mjs + driver mysql2)
mkdir -p ~/api-estoque && cd ~/api-estoque
# (copiar o index.mjs para esta pasta)
npm init -y >/dev/null
npm install mysql2 --omit=dev
zip -qr ../api-estoque.zip .
cd ~

# 4) Lambda dentro da VPC, usando a LabRole (o Learner Lab nao permite criar roles)
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
ROLE=arn:aws:iam::$ACCOUNT:role/LabRole
SUBNETS=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC \
  Name=availability-zone,Values=us-east-1a,us-east-1b \
  --query 'Subnets[].SubnetId' --output text | tr '\t' ',')

aws lambda create-function --function-name api-estoque \
  --runtime nodejs20.x --handler index.handler --role $ROLE \
  --zip-file fileb://api-estoque.zip --timeout 10 --memory-size 256 \
  --vpc-config SubnetIds=$SUBNETS,SecurityGroupIds=$SG_LAMBDA \
  --environment "Variables={DB_HOST=pendente,DB_USER=admin,DB_PASS=$DB_PASS,DB_NAME=estoque}" \
  --description 'API REST do estoque de pastilhas (DDA)'

# 5) API Gateway (HTTP API) com integracao proxy para a Lambda
LAMBDA_ARN=arn:aws:lambda:$REGIAO:$ACCOUNT:function:api-estoque
API_ID=$(aws apigatewayv2 create-api --name api-estoque-dda --protocol-type HTTP --query ApiId --output text)
INTEG=$(aws apigatewayv2 create-integration --api-id $API_ID --integration-type AWS_PROXY \
  --integration-uri $LAMBDA_ARN --payload-format-version 2.0 --query IntegrationId --output text)

for r in 'GET /pastilhas' 'POST /pastilhas' 'GET /pastilhas/{id}'; do
  aws apigatewayv2 create-route --api-id $API_ID --route-key "$r" --target integrations/$INTEG
done

aws apigatewayv2 create-stage --api-id $API_ID --stage-name '$default' --auto-deploy

# Permite que o API Gateway invoque a Lambda
aws lambda add-permission --function-name api-estoque --statement-id apigateway-invoke \
  --action lambda:InvokeFunction --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:$REGIAO:$ACCOUNT:$API_ID/*/*"

# 6) Quando o RDS ficar "available", passar o endereco dele para a Lambda
aws rds wait db-instance-available --db-instance-identifier estoque-db
DB_HOST=$(aws rds describe-db-instances --db-instance-identifier estoque-db \
  --query 'DBInstances[0].Endpoint.Address' --output text)
aws lambda update-function-configuration --function-name api-estoque \
  --environment "Variables={DB_HOST=$DB_HOST,DB_USER=admin,DB_PASS=$DB_PASS,DB_NAME=estoque}"

echo "API disponivel em: https://$API_ID.execute-api.$REGIAO.amazonaws.com/pastilhas"

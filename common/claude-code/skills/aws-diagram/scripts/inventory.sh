#!/usr/bin/env bash
# Read-only AWS inventory for aws-diagram. Usage: inventory.sh <profile> <region> <outdir>
set -euo pipefail

profile=${1:?profile}
region=${2:?region}
out=${3:?outdir}
mkdir -p "$out"
export AWS_PROFILE=$profile AWS_REGION=$region AWS_PAGER=""

aws sts get-caller-identity --query Account --output text >"$out/account.txt"

grab() {
  local name=$1
  shift
  if ! aws "$@" >"$out/$name.json" 2>"$out/$name.err"; then
    echo "skip $name: $(head -c 160 "$out/$name.err")" >&2
    echo '{}' >"$out/$name.json"
  fi
  rm -f "$out/$name.err"
}

grab vpcs ec2 describe-vpcs
grab subnets ec2 describe-subnets
grab route-tables ec2 describe-route-tables
grab igws ec2 describe-internet-gateways
grab nats ec2 describe-nat-gateways
grab vpc-endpoints ec2 describe-vpc-endpoints
grab enis ec2 describe-network-interfaces
grab instances ec2 describe-instances
grab security-groups ec2 describe-security-groups
grab load-balancers elbv2 describe-load-balancers
grab target-groups elbv2 describe-target-groups
grab asgs autoscaling describe-auto-scaling-groups
grab rds rds describe-db-instances
grab lambdas lambda list-functions
grab event-source-mappings lambda list-event-source-mappings
grab apis apigatewayv2 get-apis
grab rest-apis apigateway get-rest-apis
grab ecs-clusters ecs list-clusters
grab eks-clusters eks list-clusters
grab sns-topics sns list-topics
grab sns-subscriptions sns list-subscriptions
grab sqs sqs list-queues
grab dynamodb dynamodb list-tables
grab s3 s3api list-buckets
grab event-rules events list-rules
grab cloudfront cloudfront list-distributions
grab tagged resourcegroupstaggingapi get-resources

# Never keep secret values on disk: env var names stay, values and e-mail endpoints go.
jq '(.Functions[]?.Environment.Variables // empty) |= with_entries(.value = "<redacted>")' \
  "$out/lambdas.json" >"$out/lambdas.tmp" && mv "$out/lambdas.tmp" "$out/lambdas.json"
jq '(.Subscriptions[]? | select(.Protocol == "email" or .Protocol == "email-json" or .Protocol == "sms") | .Endpoint) = "<redacted>"' \
  "$out/sns-subscriptions.json" >"$out/sns.tmp" && mv "$out/sns.tmp" "$out/sns-subscriptions.json"

for lb in $(jq -r '.LoadBalancers[]?.LoadBalancerArn' "$out/load-balancers.json"); do
  aws elbv2 describe-listeners --load-balancer-arn "$lb"
done | jq -s '{Listeners: [.[].Listeners[]]}' >"$out/listeners.json"

for tg in $(jq -r '.TargetGroups[]?.TargetGroupArn' "$out/target-groups.json"); do
  aws elbv2 describe-target-health --target-group-arn "$tg" |
    jq --arg tg "$tg" '{TargetGroupArn: $tg, Targets: .TargetHealthDescriptions}'
done | jq -s '{TargetHealth: .}' >"$out/target-health.json"

for api in $(jq -r '.Items[]?.ApiId' "$out/apis.json"); do
  jq -n --arg api "$api" \
    --argjson routes "$(aws apigatewayv2 get-routes --api-id "$api")" \
    --argjson ints "$(aws apigatewayv2 get-integrations --api-id "$api")" \
    '{ApiId: $api, Routes: $routes.Items, Integrations: $ints.Items}'
done | jq -s '{Apis: .}' >"$out/api-wiring.json"

for rule in $(jq -r '.Rules[]?.Name' "$out/event-rules.json"); do
  aws events list-targets-by-rule --rule "$rule" |
    jq --arg rule "$rule" '{Rule: $rule, Targets: [.Targets[].Arn]}'
done | jq -s '{RuleTargets: .}' >"$out/rule-targets.json"

for api in $(jq -r '.items[]?.id' "$out/rest-apis.json"); do
  aws apigateway get-resources --rest-api-id "$api" --embed methods |
    jq --arg api "$api" '{RestApiId: $api, Integrations: [.items[] | {path, methods: [(.resourceMethods // {}) | to_entries[] | {method: .key, uri: .value.methodIntegration.uri}]}]}'
done | jq -s '{RestApis: .}' >"$out/rest-api-wiring.json"

for c in $(jq -r '.clusterArns[]?' "$out/ecs-clusters.json"); do
  jq -n --arg c "$c" --argjson s "$(aws ecs list-services --cluster "$c")" '{Cluster: $c, Services: $s.serviceArns}'
done | jq -s '{EcsServices: .}' >"$out/ecs-services.json"

echo "account $(cat "$out/account.txt") · $region"
jq -r '.Vpcs[]? | "vpc \(.VpcId) \(.CidrBlock) default=\(.IsDefault)"' "$out/vpcs.json"
jq -r '.NetworkInterfaces | group_by(.VpcId)[] | "  enis in \(.[0].VpcId): \(length)"' "$out/enis.json"
count() { printf '%-18s %s\n' "$1" "$(jq "$2" "$out/$1.json" 2>/dev/null || echo '?')"; }
count instances '[.Reservations[]?.Instances[]] | length'
count load-balancers '.LoadBalancers | length'
count lambdas '.Functions | length'
count apis '.Items | length'
count rds '.DBInstances | length'
count dynamodb '.TableNames | length'
count s3 '.Buckets | length'
count sns-topics '.Topics | length'
count event-rules '.Rules | length'
count ecs-clusters '.clusterArns | length'
count security-groups '.SecurityGroups | length'
echo "tagged resources by type:"
jq -r '.ResourceTagMappingList[]?.ResourceARN | split(":") | "\(.[2]):\(.[5] | split("/")[0])"' "$out/tagged.json" |
  grep -v '^resource-groups:' | sort | uniq -c | sort -rn | head -20

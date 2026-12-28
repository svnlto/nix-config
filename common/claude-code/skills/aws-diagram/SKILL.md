---
name: aws-diagram
description: Use when asked to diagram, map or visualise the resources that exist in a live AWS account or region — Cloudcraft-style or isometric architecture pictures, "what is running in this account", an inventory snapshot to share as an artifact or a self-contained HTML file in Teams or Slack. NOT for designing a new architecture (that is `architecture-designer`) or drawing from Terraform code alone.
---

# AWS diagram

Turn a read-only scan of one AWS account and region into an isometric,
Cloudcraft-style HTML page: VPC and subnet plates, typed blocks, labelled
links, findings and a drawn-versus-present tally. You write a JSON model;
the bundled template lays it out and draws it. The model holds no
coordinates, so a messy picture is fixed by regrouping, never by
nudging positions.

`<skill-dir>` below is this skill's base directory.

## Steps

1. **Agree the target.** Ask for the profile, region and scope (one VPC,
   one workload or tag, or the whole region). List profile names with
   `grep '^\[' ~/.aws/config`; never read `~/.aws/credentials`. An expired
   SSO token needs the user: suggest
   `! aws sso login --sso-session <name>`.
2. **Scan.** Write to a scratch directory, never the repo:

   ```bash
   nix shell --inputs-from ~/.config/nix nixpkgs#awscli2 nixpkgs#jq -c \
     bash <skill-dir>/scripts/inventory.sh <profile> <region> <scratch>/inv
   ```

   It prints a summary and redacts Lambda env values and e-mail
   endpoints. Follow up with targeted `describe-*`, `list-*` or `get-*`
   calls where wiring is unclear. Never call anything that changes state
   or returns secret values (`secretsmanager get-secret-value`,
   `ssm get-parameter --with-decryption`).
3. **Find the links** with `jq` over the files: listener → target group →
   target (`listeners`, `target-health`), API route → integration
   (`api-wiring`, `rest-api-wiring`), SNS subscription, event source
   mapping, rule target (`rule-targets`), security group references. A
   link whose target is absent from the scan is a finding: confirm it
   with a direct `describe-*` call on that target before calling it
   missing.
4. **Choose what to draw.** Keep it to about 30 blocks: what serves
   traffic, what is wired together, what is broken. One block may stand
   for many (label it "51 buckets"); it counts once as drawn. Count the
   rest in `coverage` and name it in `note`.
5. **Write `model.json`** (format below). The title states the main
   finding, not the account name.
6. **Build and look:**

   ```bash
   python3 <skill-dir>/scripts/build.py model.json map.html
   nix shell --inputs-from ~/.config/nix nixpkgs#nodejs nixpkgs#librsvg -c bash -c \
     'node <skill-dir>/scripts/preview.mjs map.html map.svg && rsvg-convert map.svg -o map.png'
   ```

   Read `map.png`. It shows the map only; the headline, figures and
   findings come straight from the model. Tall blocks at the back of a
   plate rise past its edge: that is the isometric view, not overflow.
   If labels collide or links cross, change the model — split a group,
   reorder nodes, shorten labels — and rebuild.
7. **Deliver.** `map.html` makes no network requests: create it as an
   artifact, or copy it somewhere durable (such as `~/Downloads`) to post
   in Teams or Slack. Say it is a snapshot with the scan date.

## Model

```json
{
  "name": "Short page title",
  "title": "Headline stating the finding",
  "meta": "account alias · region · read-only scan on <date>",
  "alt": "One sentence on what the picture shows, for screen readers",
  "figures": [{ "value": "4,320", "text": "runs a day aimed at a missing cluster", "hot": true }],
  "vpcs": [{
    "label": "VPC prod", "sub": "10.0.0.0/16", "attached": ["igw"],
    "subnets": [{ "label": "app-a", "sub": "eu-west-1a · 10.0.1.0/24", "kind": "public", "nodes": ["alb"] }]
  }],
  "groups": [{ "label": "Async jobs", "warn": false, "nodes": ["rule", "fn"] }],
  "nodes": [{
    "id": "fn", "type": "lambda", "label": "resize-images", "sub": "Lambda · python3.12",
    "state": "stopped", "warn": false, "info": { "Type": "Lambda function", "Name": "resize-images-prod" }
  }],
  "edges": [{ "from": "rule", "to": "fn", "label": "every 5 min", "kind": "config" }],
  "findings": [{ "title": "What to do", "body": "Evidence, and what was not checked", "severe": true }],
  "coverage": [["Lambda functions", 4, 15]],
  "note": "What the map leaves out",
  "footer": ["Which calls the map came from; that it is a snapshot"]
}
```

- Every node sits in exactly one subnet, group or VPC `attached` list;
  `build.py` rejects anything else. Regional services go in `groups`.
  A load balancer spanning subnets goes in the first; name the others
  in `sub` or `info`.
- `type`: `ec2 lambda ecs ecs-service eks asg alb nlb apigw igw nat vpce
  tgw cloudfront route53 sns sqs eventbridge stepfunctions kinesis
  dynamodb rds aurora elasticache s3 efs kms secret external other`.
- `state`: `stopped` fades the block; `missing` draws a red ghost for a
  target that is referenced but does not exist.
- `kind`: `config` for links read from configuration, `inferred` (dashed)
  for links guessed from names, `broken` (red) for links to nothing.
  `to: null` draws a stub, for example a load balancer with no targets.
- Inside a group, linked nodes flow left to right in edge order. Put the
  source of a chain first.
- `figures` are the key numbers under the headline; `hot` colours one
  red. A container's `sub` is its second label line (AZ and CIDR).
- `info` is shown on click. Put identifiers and evidence there, never
  secret values.

## Common mistakes

| Mistake | Fix |
| --- | --- |
| Drawing every resource | Scope to about 30 blocks; tally the rest in `coverage` |
| A name match drawn as a solid link | `kind: inferred`, and say so in `info` |
| Repeating one label on several links into the same block | Label it once; the renderer drops repeats per target |
| A finding stated as fact without a check | Name what was checked and what was not |
| Sharing outside the org without a look | The page holds account IDs, CIDRs and names; check them first |

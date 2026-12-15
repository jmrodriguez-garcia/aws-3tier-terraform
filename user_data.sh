#!/bin/bash
# Boot script for the app instances: installs Apache and builds a status page
# with this instance's metadata (read through IMDSv2).
dnf install -y httpd

TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
meta() { curl -s -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }

INSTANCE_ID=$(meta instance-id)
AZ=$(meta placement/availability-zone)
PRIVATE_IP=$(meta local-ipv4)
INSTANCE_TYPE=$(meta instance-type)
BOOT_TIME=$(date -u +"%Y-%m-%d %H:%M UTC")

cat > /var/www/html/index.html <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${project_name}</title>
<style>
  body { margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
         font-family: system-ui, -apple-system, "Segoe UI", sans-serif; background: #0f1b2d; color: #e8eef6; }
  .card { width: min(640px, 92vw); background: #16263d; border: 1px solid #2a3f5f; border-radius: 16px; padding: 32px; }
  h1 { margin: 0 0 4px; font-size: 1.6rem; }
  .sub { margin: 0 0 24px; color: #9fb3cc; }
  .flow { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin-bottom: 24px; font-size: .9rem; }
  .step { padding: 6px 12px; border-radius: 999px; background: #22354f; }
  .here { background: #ff9900; color: #0f1b2d; font-weight: 600; }
  table { width: 100%; border-collapse: collapse; }
  td { padding: 10px 0; border-top: 1px solid #2a3f5f; }
  td:first-child { color: #9fb3cc; width: 45%; }
  td:last-child { font-family: ui-monospace, Consolas, monospace; }
  .az { color: #ff9900; font-weight: 700; }
  .hint { margin: 24px 0 0; color: #9fb3cc; font-size: .9rem; }
</style>
</head>
<body>
  <div class="card">
    <h1>AWS 3-Tier Architecture</h1>
    <p class="sub">Deployed with Terraform &middot; ${project_name}</p>
    <div class="flow">
      <span class="step">Internet</span> &rarr;
      <span class="step">Application Load Balancer</span> &rarr;
      <span class="step here">EC2 (this instance)</span> &rarr;
      <span class="step">RDS MySQL Multi-AZ</span>
    </div>
    <table>
      <tr><td>Availability Zone</td><td class="az">$AZ</td></tr>
      <tr><td>Instance ID</td><td>$INSTANCE_ID</td></tr>
      <tr><td>Private IP</td><td>$PRIVATE_IP</td></tr>
      <tr><td>Instance type</td><td>$INSTANCE_TYPE</td></tr>
      <tr><td>Launched</td><td>$BOOT_TIME</td></tr>
    </table>
    <p class="hint">Refresh the page: the load balancer spreads requests across instances in different Availability Zones.</p>
  </div>
</body>
</html>
HTML

systemctl enable --now httpd

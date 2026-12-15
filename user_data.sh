#!/bin/bash
# Boot script for the app instances.
# Installs Apache and builds a status page that shows the three tiers:
#   1. Presentation: the ALB that forwarded the request
#   2. Application:  this instance (metadata read through IMDSv2)
#   3. Data:         a live connectivity check against the RDS endpoint
dnf install -y httpd

TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
meta() { curl -sf -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }

INSTANCE_ID=$(meta instance-id)
AZ=$(meta placement/availability-zone)
PRIVATE_IP=$(meta local-ipv4)
INSTANCE_TYPE=$(meta instance-type)
MAC=$(meta mac)
SUBNET_CIDR=$(meta network/interfaces/macs/$MAC/subnet-ipv4-cidr-block)
PUBLIC_IP=$(meta public-ipv4 || true)
[ -z "$PUBLIC_IP" ] && PUBLIC_IP="none (private subnet)"
BOOT_TIME=$(date -u +"%Y-%m-%d %H:%M UTC")

# --- Data tier check: open a TCP connection to MySQL and read its greeting ---
DB_HOST="${db_host}"
DB_STATE="off"; DB_TEXT="Not deployed"; DB_DETAIL="enable_paid_resources = false"
if [ -n "$DB_HOST" ]; then
  DB_STATE="down"; DB_TEXT="Unreachable"; DB_DETAIL="$DB_HOST:3306"
  for attempt in $(seq 1 30); do
    START=$(date +%s%N)
    GREETING=$(timeout 3 bash -c "exec 3<>/dev/tcp/$DB_HOST/3306 && head -c 64 <&3" 2>/dev/null | tr -dc '[:print:]')
    END=$(date +%s%N)
    if [ -n "$GREETING" ]; then
      VERSION=$(echo "$GREETING" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
      LATENCY=$(( (END - START) / 1000000 ))
      DB_STATE="up"; DB_TEXT="Connected &middot; MySQL $VERSION"
      DB_DETAIL="$DB_HOST:3306 &middot; $LATENCY ms"
      break
    fi
    sleep 10
  done
fi

cat > /var/www/html/index.html <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${project_name} &middot; 3-tier status</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; min-height: 100vh; padding: 40px 16px; font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
         background: #0f1b2d; color: #e8eef6; display: flex; justify-content: center; align-items: center; }
  main { width: min(1040px, 100%); }
  header { margin-bottom: 28px; }
  h1 { margin: 0; font-size: 1.9rem; }
  .sub { margin: 6px 0 0; color: #9fb3cc; }
  .tiers { display: grid; grid-template-columns: 1fr auto 1fr auto 1fr; align-items: stretch; gap: 12px; }
  .arrow { align-self: center; color: #5b7394; font-size: 1.6rem; }
  .tier { background: #16263d; border: 1px solid #2a3f5f; border-radius: 14px; padding: 20px; }
  .tier.here { border-color: #ff9900; box-shadow: 0 0 0 1px #ff9900 inset; }
  .num { font-size: .75rem; letter-spacing: .08em; text-transform: uppercase; color: #9fb3cc; }
  h2 { margin: 4px 0 2px; font-size: 1.15rem; }
  .svc { margin: 0 0 14px; color: #c9d6e6; font-size: .92rem; }
  .badge { display: inline-block; padding: 4px 10px; border-radius: 999px; font-size: .8rem; font-weight: 600; margin-bottom: 12px; }
  .up { background: #10391f; color: #4ade80; } .down { background: #451a1a; color: #f87171; }
  .off { background: #2a3445; color: #9fb3cc; } .self { background: #ff9900; color: #0f1b2d; }
  dl { margin: 0; display: grid; grid-template-columns: auto 1fr; gap: 6px 12px; font-size: .85rem; }
  dt { color: #9fb3cc; } dd { margin: 0; font-family: ui-monospace, Consolas, monospace; word-break: break-all; }
  .az { color: #ff9900; font-weight: 700; }
  footer { margin-top: 22px; color: #9fb3cc; font-size: .88rem; }
  @media (max-width: 820px) { .tiers { grid-template-columns: 1fr; } .arrow { transform: rotate(90deg); justify-self: center; } }
</style>
</head>
<body>
<main>
  <header>
    <h1>AWS 3-Tier Architecture</h1>
    <p class="sub">Deployed with Terraform &middot; eu-west-1 &middot; ${project_name}</p>
  </header>

  <section class="tiers">
    <article class="tier">
      <div class="num">Tier 1 &middot; Presentation</div>
      <h2>Load balancer</h2>
      <p class="svc">Application Load Balancer</p>
      <span class="badge up">&#10003; Request received</span>
      <dl>
        <dt>Subnets</dt><dd>public, 2 AZs</dd>
        <dt>Listener</dt><dd>HTTP :80</dd>
        <dt>Security</dt><dd>SG alb &larr; 0.0.0.0/0</dd>
      </dl>
    </article>

    <div class="arrow">&rarr;</div>

    <article class="tier here">
      <div class="num">Tier 2 &middot; Application</div>
      <h2>Web server</h2>
      <p class="svc">EC2 in an Auto Scaling Group</p>
      <span class="badge self">&#9679; This instance answered</span>
      <dl>
        <dt>AZ</dt><dd class="az">$AZ</dd>
        <dt>Instance</dt><dd>$INSTANCE_ID</dd>
        <dt>Type</dt><dd>$INSTANCE_TYPE</dd>
        <dt>Private IP</dt><dd>$PRIVATE_IP</dd>
        <dt>Subnet</dt><dd>$SUBNET_CIDR</dd>
        <dt>Public IP</dt><dd>$PUBLIC_IP</dd>
        <dt>Security</dt><dd>SG app &larr; SG alb</dd>
      </dl>
    </article>

    <div class="arrow">&rarr;</div>

    <article class="tier">
      <div class="num">Tier 3 &middot; Data</div>
      <h2>Database</h2>
      <p class="svc">RDS MySQL Multi-AZ</p>
      <span class="badge $DB_STATE">$DB_TEXT</span>
      <dl>
        <dt>Endpoint</dt><dd>$DB_DETAIL</dd>
        <dt>Subnets</dt><dd>private, 2 AZs</dd>
        <dt>Failover</dt><dd>standby in the other AZ</dd>
        <dt>Security</dt><dd>SG db &larr; SG app</dd>
      </dl>
    </article>
  </section>

  <footer>
    Page generated at boot ($BOOT_TIME). Refresh: the load balancer spreads requests across instances in different Availability Zones.
  </footer>
</main>
</body>
</html>
HTML

systemctl enable --now httpd

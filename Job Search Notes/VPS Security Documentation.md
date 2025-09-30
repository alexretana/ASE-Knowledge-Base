# VPS Security Documentation

## Security Architecture Overview

This VPS uses a defense-in-depth approach with UFW firewall + Tailscale VPN to protect services while allowing secure remote access.

### Security Layers

1. **UFW Firewall** - Blocks all incoming traffic except SSH and Tailscale
2. **SSH Key Authentication** - Password authentication disabled, requires private key
3. **Tailscale VPN** - All services accessible only through encrypted VPN tunnel
4. **Docker Port Binding** - Services explicitly bound to Tailscale IP to prevent public exposure

---

## Current Firewall Configuration

```bash
# View current rules
ufw status verbose
```

**Active Rules:**

```
To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere          # SSH (key required)
Anywhere on tailscale0     ALLOW IN    Anywhere          # Tailscale VPN traffic
```

**Default Policies:**

- Incoming: DENY (block everything not explicitly allowed)
- Outgoing: ALLOW (apps can call external APIs/services freely)

---

## Tailscale Configuration

**Installed on:**

- Home desktop
- Digital Ocean droplet

**Access services via:**

- Tailscale IP: `100.64.x.x` (check with `tailscale ip -4`)
- Or hostname: `your-machine-name` (set in Tailscale admin panel)

**Admin panel:** https://login.tailscale.com/admin/machines

---

## Docker Security Requirements

### ⚠️ CRITICAL: Always Bind to Tailscale IP

Docker **bypasses UFW rules** by default. If you expose ports without specifying the Tailscale IP, they will be **publicly accessible to the entire internet**, regardless of your firewall rules.

### Environment Variable Setup

The `TAILSCALE_IP` environment variable is configured for easy reference:

**Shell access:**

```bash
# Already configured in ~/.bashrc
echo $TAILSCALE_IP
# Output: 100.64.x.x
```

**Docker Compose projects:**

```bash
# Create .env file in project directory
echo "TAILSCALE_IP=$(tailscale ip -4)" > .env
```

---

## Docker Compose Template (SAFE)

```yaml
# docker-compose.yml
services:
  your-service:
    image: your-image
    ports:
      - "${TAILSCALE_IP}:8080:8080"  # ✅ SAFE - Only accessible via Tailscale
    volumes:
      - data:/app/data

volumes:
  data:
```

**Before starting:**

```bash
# Ensure .env file exists with Tailscale IP
echo "TAILSCALE_IP=$(tailscale ip -4)" > .env

# Start services
docker-compose up -d
```

---

## Common Mistakes & How to Avoid Them

### ❌ UNSAFE: Default Port Binding

```yaml
ports:
  - "8080:8080"  # Binds to 0.0.0.0 - PUBLICLY EXPOSED!
```

### ✅ SAFE: Tailscale IP Binding

```yaml
ports:
  - "${TAILSCALE_IP}:8080:8080"  # Only accessible via VPN
```

### ❌ UNSAFE: Explicit 0.0.0.0 Binding

```yaml
ports:
  - "0.0.0.0:8080:8080"  # PUBLICLY EXPOSED!
```

### ✅ SAFE: Localhost Binding (if service only needs local access)

```yaml
ports:
  - "127.0.0.1:8080:8080"  # Only accessible from droplet itself
```

---

## Verification Checklist

After deploying any new service, verify it's properly secured:

### 1. Check What's Listening

```bash
ss -tlnp | grep LISTEN
```

**Look for:**

- ✅ `100.64.x.x:PORT` - Safe (Tailscale only)
- ✅ `127.0.0.1:PORT` - Safe (localhost only)
- ❌ `0.0.0.0:PORT` - **DANGER** (publicly exposed)

### 2. Test from Tailscale Network

```bash
# From your home computer (on Tailscale)
curl http://100.64.x.x:PORT
# Should work ✅
```

### 3. Test from Public Internet

```bash
# From phone/computer NOT on Tailscale
curl http://your-public-ip:PORT
# Should timeout or refuse connection ✅
```

### 4. Online Port Scanner (optional)

Visit https://www.yougetsignal.com/tools/open-ports/ and check your public IP + port. Should show: "Port is closed" ✅

---

## Modifying Firewall Rules

### Allow a New Port (if absolutely necessary)

```bash
# Allow specific port from anywhere (use sparingly)
ufw allow 443/tcp

# Allow port only from specific IP
ufw allow from 1.2.3.4 to any port 443 proto tcp

# Verify changes
ufw status numbered
```

### Remove a Rule

```bash
# List rules with numbers
ufw status numbered

# Delete by number
ufw delete [number]
```

### Disable/Enable Firewall

```bash
# Disable (temporary, for troubleshooting)
ufw disable

# Re-enable
ufw enable
```

---

## Managing Tailscale

### Check Tailscale Status

```bash
tailscale status
```

### Get Current Tailscale IP

```bash
tailscale ip -4
```

### Restart Tailscale Service

```bash
systemctl restart tailscaled
tailscale up
```

### Update Tailscale

```bash
apt update && apt upgrade tailscale
```

---

## SSH Access Management

### Current Setup

- SSH access on port 22
- Key-based authentication only (password auth disabled)
- Private key location: Home desktop

### Add New SSH Key

```bash
# On the new machine, generate key
ssh-keygen -t ed25519 -C "your-email@example.com"

# Copy public key to server
ssh-copy-id -i ~/.ssh/id_ed25519.pub root@your-server-ip

# Or manually append to authorized_keys
cat new_key.pub >> ~/.ssh/authorized_keys
```

### Remove SSH Key

```bash
# Edit authorized_keys
nano ~/.ssh/authorized_keys

# Delete the line with the key you want to remove
```

---

## Updating Tailscale IP After Changes

If your Tailscale IP changes (rare, but possible):

### Update Environment Variable

```bash
# Update .bashrc
source ~/.bashrc  # This auto-updates $TAILSCALE_IP

# Update .env files for all docker-compose projects
cd /path/to/project
echo "TAILSCALE_IP=$(tailscale ip -4)" > .env
docker-compose up -d
```

---

## Troubleshooting

### Service Not Accessible via Tailscale

```bash
# 1. Check Tailscale is running
tailscale status

# 2. Verify service is bound to Tailscale IP
ss -tlnp | grep PORT

# 3. Check firewall allows Tailscale interface
ufw status | grep tailscale0

# 4. Ping Tailscale IP from home computer
ping 100.64.x.x
```

### Accidentally Exposed Service Publicly

```bash
# 1. Stop the container immediately
docker stop container-name

# 2. Update docker-compose.yml to bind to ${TAILSCALE_IP}

# 3. Restart
docker-compose up -d

# 4. Verify with ss -tlnp
```

### Locked Out of SSH

- Use Digital Ocean console access via web dashboard
- Check UFW rules: `ufw status`
- Verify SSH is allowed: should see `22/tcp ALLOW`

---

## Best Practices Summary

1. **Always use `${TAILSCALE_IP}` in docker-compose port bindings**
2. **Create `.env` file in each project directory**
3. **Verify port bindings with `ss -tlnp` after deployment**
4. **Never bind to `0.0.0.0` unless you want public access**
5. **Keep Tailscale updated**: `apt update && apt upgrade tailscale`
6. **Regularly audit open ports**: `ss -tlnp | grep LISTEN`
7. **Use strong container auth** even behind VPN (defense in depth)

---

## Quick Reference Commands

```bash
# Check firewall status
ufw status verbose

# Check what's listening
ss -tlnp | grep LISTEN

# Get Tailscale IP
tailscale ip -4

# Update .env for docker project
echo "TAILSCALE_IP=$(tailscale ip -4)" > .env

# Restart services after config change
docker-compose up -d

# Check Tailscale connection
tailscale status
```

---

**Last Updated:** [Current Date]  
**Maintained By:** [Your Name]
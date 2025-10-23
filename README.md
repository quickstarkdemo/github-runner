# GitHub Self-Hosted Runner with Datadog CI

Custom GitHub Actions runner with Node.js 20 and Datadog CI pre-installed. This eliminates the need to install these tools in every workflow run.

## Features

- **Base**: `myoung34/github-runner:latest`
- **Node.js**: Version 20 LTS with npm
- **Datadog CI**: Pre-installed for deployment tracking and observability
- **Docker**: Access to Docker socket for containerized workflows
- **Persistent Storage**: Cached tools, npm packages, and pip packages

## Quick Start

### 1. Prerequisites

- Docker installed and running
- Docker Hub account (for pushing custom image)
- GitHub Personal Access Token with `admin:org` scope
- Datadog API and App keys (optional, for observability)

### 2. Configuration

Copy the environment template and fill in your values:

```bash
cp .env.example .env
```

Edit `.env` with your actual credentials:

```bash
# Required
ORG_NAME=your-github-org
ACCESS_TOKEN=your_github_personal_access_token
RUNNER_NAME=your-runner-name

# Optional (for Datadog integration)
DD_API_KEY=your_datadog_api_key
DD_APP_KEY=your_datadog_app_key
DD_SITE=datadoghq.com
DD_SERVICE=github-runner
DD_ENV=production
```

### 3. Build and Deploy

Build the custom runner image and push to Docker Hub:

```bash
./deploy.sh
```

#### Deploy Script Options

```bash
./deploy.sh [OPTIONS]

Options:
  --version X.Y.Z    Tag image with semantic version (in addition to 'latest')
  --skip-push        Build and test only, don't push to Docker Hub
  --skip-tests       Skip image verification tests
  --help, -h         Show this help message
```

#### Examples

```bash
# Standard deployment
./deploy.sh

# Build with version tag
./deploy.sh --version 1.0.0

# Build locally without pushing
./deploy.sh --skip-push

# Quick build without tests
./deploy.sh --skip-tests
```

### 4. Run the Runner

#### Local Machine

```bash
# Pull latest image (if pushed to Docker Hub)
docker-compose pull

# Start the runner
docker-compose up -d

# Check logs
docker-compose logs -f runner

# Check runner status
docker-compose ps
```

#### Remote Server

```bash
# Copy files to server
scp docker-compose.yml .env user@server:/path/to/runner/

# SSH to server
ssh user@server

# Navigate to runner directory
cd /path/to/runner/

# Pull and start
docker-compose pull
docker-compose up -d
```

## File Structure

```
.
├── Dockerfile.runner      # Custom runner image definition
├── docker-compose.yml     # Production-ready compose file
├── deploy.sh             # Build and deployment script
├── .env.example          # Environment variable template
├── .env                  # Your actual credentials (gitignored)
└── README.md            # This file
```

## Environment Variables

### GitHub Configuration

| Variable | Description | Default |
|----------|-------------|---------|
| `ORG_NAME` | GitHub organization name | Required |
| `ACCESS_TOKEN` | GitHub Personal Access Token | Required |
| `RUNNER_NAME` | Name for this runner instance | Required |
| `RUNNER_SCOPE` | Scope: `org` or `repo` | `org` |
| `RUNNER_GROUP` | Runner group name | `default` |
| `LABELS` | Comma-separated labels | `self-hosted,linux,x64,ubuntu,docker` |
| `EPHEMERAL` | Delete runner after each job | `false` |
| `DISABLE_AUTO_UPDATE` | Disable automatic updates | `false` |

### Datadog Configuration

| Variable | Description | Default |
|----------|-------------|---------|
| `DD_API_KEY` | Datadog API key | Optional |
| `DD_APP_KEY` | Datadog application key | Optional |
| `DD_SITE` | Datadog site | `datadoghq.com` |
| `DD_SERVICE` | Service name in Datadog | `github-runner` |
| `DD_ENV` | Environment name | `development` |

## Volumes

The runner uses persistent volumes for caching and configuration:

```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock          # Docker socket
  - /docker/appdata/github-runner/work:/tmp/runner/work # Work directory
  - /docker/appdata/github-runner/tools:/opt/hostedtoolcache # Hosted tools
  - /docker/appdata/github-runner/npm-cache:/root/.npm  # npm cache
  - /docker/appdata/github-runner/pip-cache:/root/.cache/pip # pip cache
  - /docker/appdata/github-runner/config:/runner        # Runner config
```

## Health Checks

The runner includes a health check that monitors the `Runner.Listener` process:

- **Interval**: 30 seconds
- **Timeout**: 10 seconds
- **Retries**: 3
- **Start Period**: 60 seconds

Check runner health:

```bash
docker-compose ps
# or
docker inspect github-runner-prod | jq '.[0].State.Health'
```

## Troubleshooting

### Runner not appearing in GitHub

1. Check logs: `docker-compose logs -f runner`
2. Verify `ACCESS_TOKEN` has `admin:org` scope
3. Verify `ORG_NAME` is correct
4. Check runner status in GitHub: `https://github.com/orgs/YOUR_ORG/settings/actions/runners`

### Docker socket permission denied

Ensure the runner has access to Docker socket:

```bash
# Check Docker group ID
getent group docker | cut -d: -f3

# Update docker-compose.yml group_add with correct Docker GID
```

### Tools not found in workflows

Verify installations in the image:

```bash
docker run --rm quickstark/gh-runner:latest node --version
docker run --rm quickstark/gh-runner:latest npm --version
docker run --rm quickstark/gh-runner:latest datadog-ci version
```

### Runner keeps re-registering

This is usually caused by missing config persistence. Verify the config volume is mounted:

```bash
docker-compose down
docker-compose up -d
docker-compose logs -f runner
```

## Updating the Runner

To update the runner with new tools or configurations:

1. Modify `Dockerfile.runner`
2. Rebuild and deploy: `./deploy.sh --version X.Y.Z`
3. Pull and restart: `docker-compose pull && docker-compose up -d --force-recreate`

## Security Notes

- **Never commit `.env` file** - it contains sensitive credentials
- `.env` is already in `.gitignore`
- Use GitHub Secrets for production deployments
- Rotate `ACCESS_TOKEN` regularly
- Use least-privilege tokens (only required scopes)

## License

This project uses the following base images:
- [myoung34/github-runner](https://github.com/myoung34/docker-github-actions-runner) - MIT License

## Support

For issues with:
- **This setup**: Open an issue in this repository
- **Base runner image**: See [myoung34/docker-github-actions-runner](https://github.com/myoung34/docker-github-actions-runner)
- **GitHub Actions**: See [GitHub Actions Documentation](https://docs.github.com/en/actions)
- **Datadog CI**: See [Datadog CI Documentation](https://docs.datadoghq.com/continuous_integration/)

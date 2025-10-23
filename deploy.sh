#!/bin/bash

# Deploy Script for Custom GitHub Runner with Datadog CI
# Builds custom runner image and pushes to Docker Hub
# Usage: ./deploy.sh [--version X.Y.Z] [--skip-push] [--skip-tests]

set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
IMAGE_NAME="quickstark/gh-runner"
IMAGE_TAG="latest"
VERSION=""
SKIP_PUSH=false
SKIP_TESTS=false
MULTI_ARCH=false

# Parse command line arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --version)
      VERSION="$2"
      shift 2
      ;;
    --skip-push)
      SKIP_PUSH=true
      shift
      ;;
    --skip-tests)
      SKIP_TESTS=true
      shift
      ;;
    --multi-arch)
      MULTI_ARCH=true
      shift
      ;;
    --help|-h)
      echo "Usage: $0 [OPTIONS]"
      echo ""
      echo "Options:"
      echo "  --version X.Y.Z    Tag image with semantic version (in addition to 'latest')"
      echo "  --multi-arch       Build for multiple architectures (linux/amd64,linux/arm64)"
      echo "  --skip-push        Build and test only, don't push to Docker Hub"
      echo "  --skip-tests       Skip image verification tests"
      echo "  --help, -h         Show this help message"
      exit 0
      ;;
    *)
      echo -e "${RED}Unknown option: $1${NC}"
      echo "Use --help for usage information"
      exit 1
      ;;
  esac
done

echo -e "${BLUE}=========================================="
echo "GitHub Runner Build & Deploy"
echo -e "==========================================${NC}"
echo ""

# Check prerequisites
echo -e "${BLUE}Checking prerequisites...${NC}"

if ! command -v docker &> /dev/null; then
    echo -e "${RED}❌ Docker not found!${NC}"
    echo "Please install Docker first: https://docs.docker.com/get-docker/"
    exit 1
fi

echo -e "${GREEN}✅ Docker found${NC}"
echo ""

# Build the image
echo -e "${BLUE}Building custom runner image...${NC}"
echo "Image: ${IMAGE_NAME}:${IMAGE_TAG}"
if [ -n "$VERSION" ]; then
  echo "Version tag: ${IMAGE_NAME}:${VERSION}"
fi
echo ""
echo "This will install:"
echo "  - Base: myoung34/github-runner:latest"
echo "  - Node.js 20 LTS"
echo "  - npm"
echo "  - @datadog/datadog-ci"
echo ""

if [ "$MULTI_ARCH" = true ]; then
  echo -e "${YELLOW}Building for multiple architectures (linux/amd64,linux/arm64)${NC}"
  echo ""

  # Create and use buildx builder if needed
  if ! docker buildx inspect multiarch-builder &> /dev/null; then
    echo "Creating buildx builder..."
    docker buildx create --name multiarch-builder --use
  else
    docker buildx use multiarch-builder
  fi

  # Build for multiple platforms and push directly
  if [ "$SKIP_PUSH" = false ]; then
    docker buildx build \
      --platform linux/amd64,linux/arm64 \
      -f Dockerfile.runner \
      -t "${IMAGE_NAME}:${IMAGE_TAG}" \
      --push \
      .

    if [ $? -ne 0 ]; then
      echo ""
      echo -e "${RED}❌ Multi-arch build failed!${NC}"
      exit 1
    fi

    # Tag version if specified
    if [ -n "$VERSION" ]; then
      docker buildx build \
        --platform linux/amd64,linux/arm64 \
        -f Dockerfile.runner \
        -t "${IMAGE_NAME}:${VERSION}" \
        --push \
        .
      echo -e "${GREEN}✅ Tagged as ${IMAGE_NAME}:${VERSION}${NC}"
    fi
  else
    echo -e "${YELLOW}⚠️  Multi-arch build requires push (--multi-arch with --skip-push not supported)${NC}"
    echo "Building for local architecture only..."
    docker build -f Dockerfile.runner -t "${IMAGE_NAME}:${IMAGE_TAG}" .

    if [ $? -ne 0 ]; then
      echo ""
      echo -e "${RED}❌ Build failed!${NC}"
      exit 1
    fi
  fi
else
  # Standard single-arch build
  docker build -f Dockerfile.runner -t "${IMAGE_NAME}:${IMAGE_TAG}" .

  if [ $? -ne 0 ]; then
      echo ""
      echo -e "${RED}❌ Build failed!${NC}"
      exit 1
  fi

  # Tag with version if specified
  if [ -n "$VERSION" ]; then
    docker tag "${IMAGE_NAME}:${IMAGE_TAG}" "${IMAGE_NAME}:${VERSION}"
    echo -e "${GREEN}✅ Tagged as ${IMAGE_NAME}:${VERSION}${NC}"
  fi
fi

echo ""
echo -e "${GREEN}✅ Build successful!${NC}"
echo ""

# Display image info
docker images "${IMAGE_NAME}" --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
echo ""

# Test the image (skip for multi-arch builds as they're pushed directly)
if [ "$SKIP_TESTS" = false ] && [ "$MULTI_ARCH" = false ]; then
  echo -e "${BLUE}🧪 Testing image...${NC}"
  echo ""

  echo "Checking Node.js..."
  if ! docker run --rm --entrypoint node "${IMAGE_NAME}:${IMAGE_TAG}" --version 2>&1 | grep -q "v"; then
    echo -e "${RED}❌ Node.js check failed!${NC}"
    exit 1
  fi
  docker run --rm --entrypoint node "${IMAGE_NAME}:${IMAGE_TAG}" --version

  echo "Checking npm..."
  if ! docker run --rm --entrypoint npm "${IMAGE_NAME}:${IMAGE_TAG}" --version 2>&1 | grep -q "[0-9]"; then
    echo -e "${RED}❌ npm check failed!${NC}"
    exit 1
  fi
  docker run --rm --entrypoint npm "${IMAGE_NAME}:${IMAGE_TAG}" --version

  echo "Checking datadog-ci..."
  if ! docker run --rm --entrypoint datadog-ci "${IMAGE_NAME}:${IMAGE_TAG}" version 2>&1 | grep -q "v"; then
    echo -e "${RED}❌ datadog-ci check failed!${NC}"
    exit 1
  fi
  docker run --rm --entrypoint datadog-ci "${IMAGE_NAME}:${IMAGE_TAG}" version

  echo ""
  echo -e "${GREEN}✅ All tools verified!${NC}"
  echo ""
else
  if [ "$MULTI_ARCH" = true ]; then
    echo -e "${YELLOW}⚠️  Tests not available for multi-arch builds (already pushed)${NC}"
  else
    echo -e "${YELLOW}⚠️  Skipping tests${NC}"
  fi
  echo ""
fi

# Push to Docker Hub (skip if multi-arch already pushed)
if [ "$SKIP_PUSH" = false ] && [ "$MULTI_ARCH" = false ]; then
  echo -e "${BLUE}Preparing to push to Docker Hub...${NC}"
  echo ""

  # Check if logged in to Docker Hub
  if ! docker info 2>/dev/null | grep -q "Username:"; then
    echo -e "${YELLOW}⚠️  Not logged in to Docker Hub${NC}"
    echo "Please log in:"
    if ! docker login; then
      echo -e "${RED}❌ Docker login failed!${NC}"
      exit 1
    fi
  fi

  echo "Pushing ${IMAGE_NAME}:${IMAGE_TAG}..."
  if ! docker push "${IMAGE_NAME}:${IMAGE_TAG}"; then
    echo -e "${RED}❌ Push failed!${NC}"
    exit 1
  fi

  # Push version tag if specified
  if [ -n "$VERSION" ]; then
    echo "Pushing ${IMAGE_NAME}:${VERSION}..."
    if ! docker push "${IMAGE_NAME}:${VERSION}"; then
      echo -e "${RED}❌ Version tag push failed!${NC}"
      exit 1
    fi
  fi

  echo ""
  echo -e "${GREEN}✅ Successfully pushed to Docker Hub!${NC}"
  echo ""
  echo -e "${BLUE}Image available at: https://hub.docker.com/r/${IMAGE_NAME}${NC}"
  echo ""
elif [ "$MULTI_ARCH" = true ]; then
  echo -e "${GREEN}✅ Multi-arch image already pushed to Docker Hub!${NC}"
  echo ""
  echo -e "${BLUE}Image available at: https://hub.docker.com/r/${IMAGE_NAME}${NC}"
  echo ""
else
  echo -e "${YELLOW}⚠️  Skipping push to Docker Hub${NC}"
  echo ""
fi

# Display next steps
echo -e "${BLUE}=========================================="
echo "Next Steps"
echo -e "==========================================${NC}"
echo ""
echo -e "${GREEN}Local Deployment:${NC}"
echo "  1. Copy .env.example to .env and fill in your values:"
echo "     cp .env.example .env"
echo "     # Edit .env with your GitHub token and Datadog keys"
echo ""
echo "  2. Pull the latest image (if pushed):"
echo "     docker-compose pull"
echo ""
echo "  3. Start the runner:"
echo "     docker-compose up -d"
echo ""
echo "  4. Check runner logs:"
echo "     docker-compose logs -f runner"
echo ""
echo -e "${GREEN}Remote Server Deployment:${NC}"
echo "  1. Copy files to server:"
echo "     scp docker-compose.yml .env user@server:/path/to/runner/"
echo ""
echo "  2. On the server:"
echo "     docker-compose pull"
echo "     docker-compose up -d"
echo ""
echo -e "${BLUE}=========================================="
echo "Deployment Complete!"
echo -e "==========================================${NC}"

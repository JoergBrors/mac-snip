# Supporting tooling only (shell, Markdown, plist/JSON, localization checks).
# MacSnip itself cannot be built in Linux: AppKit, SwiftUI and ScreenCaptureKit require macOS.
FROM node:22-bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends bash python3 shellcheck git ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && npm install -g markdownlint-cli2@0.17.2
WORKDIR /work
USER node
CMD ["bash", "Scripts/validate.sh"]

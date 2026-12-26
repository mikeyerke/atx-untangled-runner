# SPDX-License-Identifier: BUSL-1.1
FROM ghcr.io/bytebot-ai/bytebot-desktop@sha256:1360480c6038bb1cb4f032c6ba93fbd2fb9ad0164fb5b50fb712dd15876ba7ba

USER root
WORKDIR /opt/atx-runner
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
RUN node node_modules/playwright-core/cli.js install --with-deps chromium

# Patch known vulnerable runtime dependencies inherited from the archived
# Bytebot desktop image. Explicit versions match Trivy fixed ranges.
# clipboardy keeps a nested cross-spawn 6.x copy for execa 1.x, so that tree
# is replaced in place after the top-level 7.x install.
RUN npm install --prefix /bytebotd --save-exact --omit=dev --no-audit --no-fund \
      @xhmikosr/decompress@10.2.2 form-data@4.0.4 proxy-addr@2.0.8 cross-spawn@7.1.0 \
    && npm install --prefix /tmp/cross-spawn-6 --omit=dev --no-audit --no-fund --no-package-lock --ignore-scripts \
      cross-spawn@6.0.7 \
    && rm -rf /bytebotd/node_modules/clipboardy/node_modules/cross-spawn \
    && cp -a /tmp/cross-spawn-6/node_modules/cross-spawn \
      /bytebotd/node_modules/clipboardy/node_modules/cross-spawn \
    && rm -rf /tmp/cross-spawn-6

COPY src ./src
COPY supervisor-atx.conf /etc/supervisor/conf.d/supervisord.conf

# The archived desktop base contains runtime-irrelevant development headers,
# USB printer discovery, and an old global npm toolchain. Remove them after the
# application and browser are installed, update remaining Ubuntu packages, and
# retain only the Node runtime required by the runner and bytebotd.
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get dist-upgrade -y \
    && DEBIAN_FRONTEND=noninteractive apt-get purge -y ipp-usb linux-libc-dev \
    && DEBIAN_FRONTEND=noninteractive apt-get autoremove -y \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /root/.npm /home/user/.npm \
      /usr/lib/node_modules/npm /usr/local/lib/node_modules/npm \
    && rm -f /usr/bin/npm /usr/bin/npx /usr/local/bin/npm /usr/local/bin/npx \
    && chown -R user:user /opt/atx-runner

ENV DISPLAY=:0 NODE_ENV=production
EXPOSE 8787

# The upstream image's supervisord command remains the container command. This
# additional program runs beside Xfce, Chromium, bytebotd, and noVNC.

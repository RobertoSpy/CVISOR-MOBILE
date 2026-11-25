FROM debian:bookworm-slim AS build
# Official source, pinned to the verified 3.47.9 commit (includes the 3.47.8 runtime security fixes).
ARG FLUTTER_VERSION=3.47.9
ARG FLUTTER_REVISION=c197ca5199e9ee5661e865596c9c07294dfab51c
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils libglu1-mesa \
    && rm -rf /var/lib/apt/lists/* \
    && git init /opt/flutter && git -C /opt/flutter remote add origin https://github.com/flutter/flutter.git \
    && git -C /opt/flutter fetch --depth 1 origin "refs/tags/${FLUTTER_VERSION}:refs/tags/${FLUTTER_VERSION}" \
    && git -C /opt/flutter checkout --detach "refs/tags/${FLUTTER_VERSION}" \
    && test "$(git -C /opt/flutter rev-parse HEAD)" = "${FLUTTER_REVISION}"
ENV PATH="/opt/flutter/bin:${PATH}" FLUTTER_SUPPRESS_ANALYTICS=true CI=true
RUN flutter config --enable-web --no-analytics && flutter precache --web
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
RUN flutter build web --release --base-href=/mobile/ --no-web-resources-cdn --no-wasm-dry-run --dart-define-from-file=config/production-web.json

FROM nginx:stable-alpine AS runtime
COPY deploy/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html/mobile
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=5s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1/health || exit 1

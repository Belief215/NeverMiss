# NeverMiss 后端多阶段镜像（支持干净检出直接 `docker compose up -d --build`）
#
# 文档转换能力（.doc/.xls → pdf/docx/xlsx）依赖 LibreOffice（镜像体积约 +500MB），
# 通过构建参数 WITH_LIBREOFFICE 按需开关：
#   - 完整构建（含文档转换）：docker build -t nevermiss-admin .
#   - 轻量构建（默认 Compose 快速启动）：docker build --build-arg WITH_LIBREOFFICE=false -t nevermiss-admin .
#
# 如需在构建期使用企业代理或 Maven 镜像，可按需传入标准构建参数：
#   --build-arg HTTPS_PROXY=http://<proxy-host>:<port>
#   --build-arg MAVEN_MIRROR_URL=https://<your-mirror>/repository/public
#
# 基础镜像说明：Alpine 使用 musl libc，无法运行 LibreOffice 的 glibc 构建，因此使用 Debian/Ubuntu 系。

# Stage 1: build Spring Boot executable JAR
FROM maven:3.9-eclipse-temurin-21 AS builder
WORKDIR /build

ARG MAVEN_MIRROR_URL=""

COPY pom.xml .
COPY src ./src
RUN --mount=type=cache,target=/root/.m2 \
    bash -ceu ' \
      SETTINGS_ARGS=""; \
      PROXY_URL="${HTTPS_PROXY:-${https_proxy:-${HTTP_PROXY:-${http_proxy:-}}}}"; \
      if [ -n "$PROXY_URL" ] || [ -n "$MAVEN_MIRROR_URL" ]; then \
        echo "<settings>" > /tmp/mvn-settings.xml; \
        if [ -n "$PROXY_URL" ]; then \
          CLEAN="${PROXY_URL#*://}"; CLEAN="${CLEAN%%/*}"; \
          HOSTPORT="${CLEAN##*@}"; \
          P_HOST="${HOSTPORT%%:*}"; P_PORT="${HOSTPORT##*:}"; \
          if [ -n "$P_HOST" ] && [ "$P_HOST" != "$P_PORT" ]; then \
            printf "<proxies><proxy><id>env-http</id><active>true</active><protocol>http</protocol><host>%s</host><port>%s</port></proxy><proxy><id>env-https</id><active>true</active><protocol>https</protocol><host>%s</host><port>%s</port></proxy></proxies>\n" \
              "$P_HOST" "$P_PORT" "$P_HOST" "$P_PORT" >> /tmp/mvn-settings.xml; \
          fi; \
        fi; \
        if [ -n "$MAVEN_MIRROR_URL" ]; then \
          printf "<mirrors><mirror><id>custom</id><mirrorOf>central</mirrorOf><url>%s</url></mirror></mirrors>\n" \
            "$MAVEN_MIRROR_URL" >> /tmp/mvn-settings.xml; \
        fi; \
        echo "</settings>" >> /tmp/mvn-settings.xml; \
        SETTINGS_ARGS="-s /tmp/mvn-settings.xml"; \
      fi; \
      mvn -B $SETTINGS_ARGS -DskipTests package; \
      rm -f /tmp/mvn-settings.xml \
    '

# Stage 2: runtime image
FROM eclipse-temurin:21-jre-noble
WORKDIR /app

ARG WITH_LIBREOFFICE=true

# eclipse-temurin:21-jre-noble 已内置 curl（用于 Docker healthcheck）；
# 仅在缺少 curl 或显式启用 WITH_LIBREOFFICE=true 时执行 apt-get，加速默认轻量构建。
RUN if ! command -v curl >/dev/null 2>&1 || [ "$WITH_LIBREOFFICE" = "true" ]; then \
        apt-get update && \
        apt-get install -y --no-install-recommends curl && \
        if [ "$WITH_LIBREOFFICE" = "true" ]; then \
            apt-get install -y --no-install-recommends \
                libreoffice-writer \
                libreoffice-calc \
                fonts-noto-cjk ; \
        fi && \
        rm -rf /var/lib/apt/lists/* ; \
    fi && \
    groupadd --system nevermiss && \
    useradd --system --gid nevermiss --create-home nevermiss

COPY --from=builder /build/target/nevermiss-admin-*.jar /app/app.jar
RUN chown nevermiss:nevermiss /app/app.jar

USER nevermiss

ENV SPRING_CONFIG_LOCATION=classpath:/application.example.yml
EXPOSE 8080

ENTRYPOINT ["java", "-jar", "/app/app.jar"]

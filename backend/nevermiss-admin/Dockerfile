# NeverMiss 后端镜像
#
# 文档转换能力（.doc/.xls → pdf/docx/xlsx）依赖 LibreOffice。
# 它是有代价的组件：镜像体积约 +500MB，且它是处理不可信文件时最需要隔离的部分。
# 因此做成**可选的构建开关**：
#
#   默认构建（含转换能力）：
#     docker build -t nevermiss-admin .
#
#   轻量构建（不含 LibreOffice）：
#     docker build --build-arg WITH_LIBREOFFICE=false -t nevermiss-admin .
#
# 轻量版无需额外配置：引擎的 isAvailable() 同时检查开关与可执行文件是否存在，
# 缺少 soffice 时会自动报告"能力未启用"，不会静默产出坏结果。
#
# 基础镜像说明：Alpine 用 musl libc，无法运行 LibreOffice 的 glibc 构建
# （社区包版本旧且常缺组件），因此使用 Debian 系。
# 详见 docs/specs/Assistant_Document_Generation.md 第 7 节。

FROM eclipse-temurin:21-jre-jammy

ARG WITH_LIBREOFFICE=true

# 只装 writer + calc（非全量套件）以控制体积。
# fonts-noto-cjk 不可省略：缺少中文字体时，中文文档转 PDF 会渲染成方框。
RUN if [ "$WITH_LIBREOFFICE" = "true" ]; then \
        apt-get update && \
        apt-get install -y --no-install-recommends \
            libreoffice-writer \
            libreoffice-calc \
            fonts-noto-cjk && \
        rm -rf /var/lib/apt/lists/* ; \
    fi

WORKDIR /app

# 将打包好的 jar 包复制到镜像中
# 注意：文件名需要和你 pom.xml 里的 artifactId 和 version 对应
COPY target/nevermiss-admin-0.0.1-SNAPSHOT.jar app.jar

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "app.jar"]

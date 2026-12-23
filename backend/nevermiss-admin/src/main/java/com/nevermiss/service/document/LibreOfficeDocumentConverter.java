package com.nevermiss.service.document;

import com.nevermiss.service.DocumentConversionException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.Semaphore;
import java.util.concurrent.TimeUnit;

/**
 * 基于本地 LibreOffice headless 的转换引擎。
 *
 * <p>两个实测约束决定了实现形态（见 Spec 7.2）：
 * <ol>
 *   <li><b>并发会失败</b>：4 个进程共用默认 profile 只成功 2 个。
 *       故每次调用用独立 {@code -env:UserInstallation}，并用信号量限制总并发。</li>
 *   <li><b>必须设超时并消费输出</b>：否则进程可能挂住。</li>
 * </ol>
 *
 * <p><b>可用性开关</b>：{@code document.conversion.enabled} 默认 true。
 * 置为 false 时 {@link #isAvailable()} 返回 false，编排层据此给出明确提示，
 * 从而支持部署"不含 LibreOffice 的轻量版本"。
 */
@Component
public class LibreOfficeDocumentConverter implements DocumentConverter {

    private static final Logger log = LoggerFactory.getLogger(LibreOfficeDocumentConverter.class);

    private static final List<String> TARGETS = List.of("pdf", "docx", "xlsx");

    /** 并发上限：LibreOffice 吃内存，限流避免拖垮服务。 */
    private static final int MAX_CONCURRENT = 2;

    private final Semaphore permits = new Semaphore(MAX_CONCURRENT, true);

    @Value("${document.conversion.enabled:true}")
    private boolean enabled;

    @Value("${document.conversion.soffice-path:/usr/bin/soffice}")
    private String sofficePath;

    @Value("${document.conversion.timeout-seconds:60}")
    private long timeoutSeconds;

    @Override
    public List<String> supportedTargets() {
        return TARGETS;
    }

    @Override
    public boolean isAvailable() {
        return enabled && Files.isExecutable(Path.of(sofficePath));
    }

    @Override
    public byte[] convert(String sourceName, byte[] source, String target) {
        // 开关必须在入口处生效：否则 enabled=false 只是"报告不可用"，
        // 实际仍会启动进程——开关就形同虚设（此缺陷由测试暴露）。
        if (!enabled) {
            throw new DocumentConversionException("文档转换功能未启用");
        }
        if (!TARGETS.contains(target)) {
            throw new DocumentConversionException("不支持转换到该格式：" + target);
        }
        if (source == null || source.length == 0) {
            throw new DocumentConversionException("源文件为空");
        }

        Path workDir = null;
        boolean acquired = false;
        try {
            acquired = permits.tryAcquire(timeoutSeconds, TimeUnit.SECONDS);
            if (!acquired) {
                throw new DocumentConversionException("转换服务繁忙，请稍后重试");
            }

            workDir = Files.createTempDirectory("doc-conv-");
            String ext = extensionOf(sourceName);
            // 输入文件名由服务端决定，不使用源文件名，避免特殊字符进入进程参数
            Path input = workDir.resolve("input." + (ext.isEmpty() ? "bin" : ext));
            Files.write(input, source);

            // 独立 profile：实测共用默认 profile 并发会失败
            Path profile = workDir.resolve("profile-" + UUID.randomUUID());

            ProcessBuilder pb = new ProcessBuilder(
                    sofficePath,
                    "--headless",
                    "--norestore",
                    "-env:UserInstallation=" + profile.toUri(),
                    "--convert-to", target,
                    "--outdir", workDir.toString(),
                    input.toString()
            );
            pb.redirectErrorStream(true);
            pb.directory(workDir.toFile());

            Process process = pb.start();
            String output = drain(process.getInputStream());

            if (!process.waitFor(timeoutSeconds, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                throw new DocumentConversionException("转换超时");
            }
            if (process.exitValue() != 0) {
                log.warn("soffice exited {}: {}", process.exitValue(), truncate(output));
                throw new DocumentConversionException("转换失败");
            }

            Path produced = workDir.resolve("input." + target);
            if (!Files.isRegularFile(produced)) {
                log.warn("soffice produced no {} file: {}", target, truncate(output));
                throw new DocumentConversionException("转换未产出文件，请确认源文件格式");
            }
            return Files.readAllBytes(produced);
        } catch (DocumentConversionException e) {
            throw e;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new DocumentConversionException("转换被中断", e);
        } catch (Exception e) {
            log.error("document conversion failed: target={}", target, e);
            throw new DocumentConversionException("转换失败", e);
        } finally {
            if (acquired) {
                permits.release();
            }
            deleteQuietly(workDir);
        }
    }

    /** 读完进程输出，避免管道缓冲填满导致进程挂起。 */
    private String drain(InputStream in) throws IOException {
        StringBuilder sb = new StringBuilder();
        byte[] buf = new byte[1024];
        int n;
        while ((n = in.read(buf)) > 0) {
            if (sb.length() < 4096) {
                sb.append(new String(buf, 0, n));
            }
        }
        return sb.toString();
    }

    private void deleteQuietly(Path dir) {
        if (dir == null) {
            return;
        }
        try (var paths = Files.walk(dir)) {
            paths.sorted(java.util.Comparator.reverseOrder()).forEach(p -> {
                try {
                    Files.deleteIfExists(p);
                } catch (IOException ignored) {
                    // 清理失败不影响结果，操作系统会回收临时目录
                }
            });
        } catch (IOException e) {
            log.warn("failed to clean temp dir: {}", dir, e);
        }
    }

    private String extensionOf(String fileName) {
        if (fileName == null) {
            return "";
        }
        int dot = fileName.lastIndexOf('.');
        return dot < 0 || dot == fileName.length() - 1
                ? "" : fileName.substring(dot + 1).toLowerCase(Locale.ROOT);
    }

    private String truncate(String s) {
        if (s == null) {
            return "";
        }
        return s.length() <= 200 ? s : s.substring(0, 200);
    }
}

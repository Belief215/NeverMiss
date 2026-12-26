import asyncio
import logging
import os
from contextlib import asynccontextmanager

import uvicorn
from fastapi import FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from api.auth import ServiceTokenMiddleware
from api.response import Result
from api.routes.assistant import router as assistant_router
from config import AIProviderConfig
from llm_service import preload_prompts, process_daily_summary, process_group_messages
from providers.deepseek import close_default_provider
from runtimes.assistant.tool_client import close_http_client
from schemas import AiBatchRequestDTO, DailySummaryRequestDTO
from validators.errors import AgentProtocolError


def _configure_logging() -> None:
    level_name = os.getenv("AI_LOG_LEVEL", "INFO").strip().upper()
    level = getattr(logging, level_name, logging.INFO)
    root = logging.getLogger()
    if not root.handlers:
        logging.basicConfig(
            level=level,
            format="%(asctime)s %(levelname)s [%(name)s] %(message)s",
            datefmt="%Y-%m-%d %H:%M:%S",
        )
    else:
        root.setLevel(level)


_configure_logging()
logger = logging.getLogger(__name__)
CONFIG = AIProviderConfig.from_env()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    preload_prompts()
    logger.info(
        "nevermiss-flashwake-ai started extraction_model=%s summary_model=%s "
        "assistant_model=%s max_concurrency=%d assistant_max_concurrency=%d "
        "max_turns=%d docs_enabled=%s",
        CONFIG.extraction_model,
        CONFIG.summary_model,
        CONFIG.assistant_model,
        CONFIG.max_concurrency,
        CONFIG.assistant_max_concurrency,
        CONFIG.max_turns,
        CONFIG.enable_docs,
    )
    try:
        yield
    finally:
        close_default_provider()
        close_http_client()
        logger.info("nevermiss-flashwake-ai shutdown complete")


app = FastAPI(
    title="智群闪醒 - AI 核心提炼引擎",
    version="0.1.0",
    lifespan=lifespan,
    docs_url="/docs" if CONFIG.enable_docs else None,
    redoc_url="/redoc" if CONFIG.enable_docs else None,
    openapi_url="/openapi.json" if CONFIG.enable_docs else None,
)
app.add_middleware(ServiceTokenMiddleware)
app.include_router(assistant_router)


def error_response(status_code: int, message: str) -> JSONResponse:
    return JSONResponse(
        status_code=status_code,
        content={"code": status_code, "msg": message},
    )


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    logger.warning("request validation failed path=%s error_count=%d", request.url.path, len(exc.errors()))
    return error_response(422, "请求参数校验失败")


@app.get("/healthz")
async def healthz():
    return Result.success({"status": "ok", "service": "nevermiss-flashwake-ai"})


@app.post("/api/analyze_group_messages")
async def analyze_messages(request: AiBatchRequestDTO):
    logger.info(
        "group analysis requested group=%s batch=%s messages=%d history=%d",
        request.groupId,
        request.batchId or "-",
        len(request.messages),
        len(request.extractedItems),
    )

    try:
        extracted_tasks = await asyncio.to_thread(process_group_messages, request)
    except AgentProtocolError as exc:
        logger.warning(
            "group analysis rejected category=agent_protocol_error group=%s batch=%s reason=%s",
            request.groupId,
            request.batchId or "-",
            str(exc)[:200],
        )
        return error_response(502, "AI 返回结果无法通过协议校验")
    except HTTPException as exc:
        logger.warning(
            "group analysis failed category=http_exception status=%s group=%s batch=%s",
            exc.status_code,
            request.groupId,
            request.batchId or "-",
        )
        return error_response(exc.status_code, "AI 服务暂不可用")
    except Exception as exc:
        logger.warning(
            "group analysis failed category=%s group=%s batch=%s reason=%s",
            type(exc).__name__,
            request.groupId,
            request.batchId or "-",
            str(exc)[:200],
        )
        return error_response(502, "AI 分析暂不可用")

    logger.info(
        "group analysis completed group=%s batch=%s outputs=%d",
        request.groupId,
        request.batchId or "-",
        len(extracted_tasks),
    )
    return Result.success(extracted_tasks)


@app.post("/api/generate_daily_summary")
async def generate_daily_summary(request: DailySummaryRequestDTO):
    logger.info(
        "daily summary requested date=%s items=%d",
        request.summaryDate,
        len(request.items),
    )

    try:
        summary_output = await asyncio.to_thread(process_daily_summary, request)
        logger.info("daily summary completed date=%s chars=%d", request.summaryDate, len(summary_output.summaryText))
        return Result.success(summary_output)
    except HTTPException as exc:
        logger.warning(
            "daily summary failed category=http_exception status=%s date=%s",
            exc.status_code,
            request.summaryDate,
        )
        return error_response(exc.status_code, "AI 每日总结暂不可用")
    except Exception as exc:
        logger.warning(
            "daily summary failed category=%s date=%s reason=%s",
            type(exc).__name__,
            request.summaryDate,
            str(exc)[:200],
        )
        return error_response(502, "AI 每日总结暂不可用")


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=8000)

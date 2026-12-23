import asyncio
import logging

from fastapi import FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from schemas import AiBatchRequestDTO, DailySummaryRequestDTO
from runtimes.controlled_agent.group_analysis import GroupAnalysisRuntime
from runtimes.controlled_agent.daily_summary import DailySummaryRuntime
from api.auth import ServiceTokenMiddleware
from api.routes.assistant import router as assistant_router
# Keep legacy aliases for tests that monkeypatch these entry points.
from llm_service import process_group_messages, process_daily_summary
import uvicorn
from harness.response import Result
from output_validation import AgentProtocolError

logger = logging.getLogger(__name__)
app = FastAPI(title="智群闪醒 - AI 核心提炼引擎")
app.add_middleware(ServiceTokenMiddleware)

group_analysis_runtime = GroupAnalysisRuntime()
daily_summary_runtime = DailySummaryRuntime()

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
        "group analysis requested group=%s messages=%d history=%d",
        request.groupId,
        len(request.messages),
        len(request.extractedItems),
    )

    try:
        # Sync executor from current module alias so tests can monkeypatch it.
        group_analysis_runtime.set_executor(process_group_messages)
        result = await asyncio.to_thread(group_analysis_runtime.execute, request)
        extracted_tasks = result.output
    except AgentProtocolError:
        logger.warning("group analysis rejected category=agent_protocol_error")
        return error_response(502, "AI 返回结果无法通过协议校验")
    except HTTPException as exc:
        logger.warning("group analysis failed category=http_exception status=%s", exc.status_code)
        return error_response(exc.status_code, "AI 服务暂不可用")
    except Exception as exc:
        logger.warning("group analysis failed category=%s", type(exc).__name__)
        return error_response(502, "AI 分析暂不可用")

    logger.info("group analysis completed outputs=%d", len(extracted_tasks))
    return Result.success(extracted_tasks)


@app.post("/api/generate_daily_summary")
async def generate_daily_summary(request: DailySummaryRequestDTO):
    logger.info(
        "daily summary requested date=%s items=%d",
        request.summaryDate,
        len(request.items),
    )

    try:
        daily_summary_runtime.set_executor(process_daily_summary)
        summary_result = await asyncio.to_thread(daily_summary_runtime.execute, request)
        logger.info("daily summary completed")
        return Result.success(summary_result.output)

    except Exception as exc:
        logger.warning("daily summary failed category=%s", type(exc).__name__)
        return error_response(502, "AI 每日总结暂不可用")


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=8000)

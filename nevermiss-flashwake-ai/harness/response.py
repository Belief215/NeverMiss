"""HTTP envelope helpers used by the FastAPI entrypoint."""


class Result:
    @staticmethod
    def success(data=None) -> "Result":
        result = Result()
        result.code = 200
        result.msg = "success"
        result.message = "success"
        if data is not None:
            result.data = data
        return result

    @staticmethod
    def error(message) -> "Result":
        result = Result()
        result.code = 500
        result.msg = message
        result.message = message
        return result

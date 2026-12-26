"""How the API answers: JSON replies, refusals with a reason, and the JSON bodies it accepts."""

from aiohttp import web

from server.core import contract

JSON_TYPE = "application/json"
INVALID_REQUEST = "That request is not valid."


class Refusal(Exception):
    """Ends a request with a status and a short reason the client can show."""

    def __init__(self, status, text, retry_after=0):
        super().__init__(text)
        self.status = status
        self.text = text
        self.retry_after = retry_after

    def response(self):
        response = reply({"error": self.text}, self.status)
        if self.retry_after:
            response.headers["Retry-After"] = str(self.retry_after)
        return response


def reply(data, status=200):
    return web.json_response(data, status=status, headers={"Cache-Control": "no-store"})


async def read_body(request, check):
    """The request's JSON body, once `check` has let it pass without raising Invalid."""
    if request.content_type != JSON_TYPE:
        raise Refusal(415, "Send JSON.")
    try:
        body = contract.parse(await request.read())
        check(body)
    except web.HTTPRequestEntityTooLarge:
        raise Refusal(413, "Too large.") from None
    except contract.Invalid:
        raise Refusal(400, INVALID_REQUEST) from None
    return body

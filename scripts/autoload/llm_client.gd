extends Node
## LLM autoload: minimal client for the Anthropic Messages API.
## Works in the browser: requests go either directly to api.anthropic.com with
## the player's own key (stored only locally in user://) and the
## "anthropic-dangerous-direct-browser-access" CORS header, or to an optional
## proxy (proxy/server.js) that keeps the key on a server.
## No key is ever hardcoded in the project.

const API_URL := "https://api.anthropic.com/v1/messages"
const MODEL := "claude-haiku-5-5"
const API_VERSION := "2026-10-21"
const TIMEOUT := 15.0

var requests_in_flight := 0
var last_error := ""


func is_available() -> bool:
	return Settings.has_llm()


func _endpoint() -> String:
	var proxy := String(Settings.get_value("proxy_url")).strip_edges()
	if proxy != "":
		return proxy
	return API_URL


func _headers() -> PackedStringArray:
	var h := PackedStringArray(["content-type: application/json", "anthropic-version: " + API_VERSION])
	var proxy := String(Settings.get_value("proxy_url")).strip_edges()
	if proxy == "":
		h.append("x-api-key: " + String(Settings.get_value("api_key")).strip_edges())
		h.append("anthropic-dangerous-direct-browser-access: true")
	return h


## Sends a request and returns {ok, text, json, error}.
## `schema` (optional) asks for structured JSON output. If the server rejects
## the request shape (HTTP 400) we retry once with a plainer request.
func complete(system_prompt: String, user_prompt: String, max_tokens := 900, schema: Dictionary = {}) -> Dictionary:
	if not is_available():
		return {"ok": false, "error": "no_key"}
	var body := {
		"model": MODEL,
		"max_tokens": max_tokens,
		"system": system_prompt,
		"messages": [{"role": "user", "content": user_prompt}],
		"thinking": {"type": "disabled"},
		"output_config": {"effort": "low"},
	}
	if not schema.is_empty():
		body["output_config"]["format"] = {"type": "json_schema", "schema": schema}
	var res := await _send(body)
	if not res.ok and int(res.get("status", 0)) == 400:
		# Retry with the most basic request shape.
		body.erase("thinking")
		body.erase("output_config")
		res = await _send(body)
	if res.ok and not schema.is_empty():
		res["json"] = extract_json(String(res.text))
		if res["json"] == null:
			res.ok = false
			res.error = "bad_json"
	return res


func _send(body: Dictionary) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	requests_in_flight += 1
	var err := http.request(_endpoint(), _headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		requests_in_flight -= 1
		http.queue_free()
		last_error = "request_failed"
		return {"ok": false, "error": "request_failed"}
	var result: Array = await http.request_completed
	requests_in_flight -= 1
	http.queue_free()
	var status: int = result[1]
	var raw: PackedByteArray = result[3]
	if int(result[0]) != HTTPRequest.RESULT_SUCCESS:
		last_error = "network (%d)" % int(result[0])
		return {"ok": false, "error": last_error, "status": 0}
	var text := raw.get_string_from_utf8()
	if status < 200 or status >= 300:
		last_error = "HTTP %d" % status
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary and parsed.has("error"):
			last_error += ": " + str(parsed["error"].get("message", ""))
		return {"ok": false, "error": last_error, "status": status}
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary):
		return {"ok": false, "error": "bad_response", "status": status}
	if String(data.get("stop_reason", "")) == "refusal":
		return {"ok": false, "error": "refusal", "status": status}
	var out := ""
	for block in data.get("content", []):
		if block is Dictionary and String(block.get("type", "")) == "text":
			out += String(block.get("text", ""))
	last_error = ""
	return {"ok": true, "text": out, "status": status}


## Pulls the first JSON object out of a model reply (tolerates code fences).
static func extract_json(text: String) -> Variant:
	var start := text.find("{")
	var end := text.rfind("}")
	if start < 0 or end <= start:
		return null
	var parsed: Variant = JSON.parse_string(text.substr(start, end - start + 1))
	return parsed if parsed is Dictionary else null


## Used by the SETTINGS screen "Test key" button.
func test_key() -> Dictionary:
	if not is_available():
		return {"ok": false, "error": "Enter an API key or a proxy URL first."}
	var res := await complete("You are a connectivity test.", "Reply with the single word OK.", 16)
	return res

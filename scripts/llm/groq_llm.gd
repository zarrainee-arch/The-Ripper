extends Node
class_name GroqLLM

signal decision_received(decision: Dictionary)
signal request_failed(error_message: String)

const API_URL = "https://api.groq.com/openai/v1/chat/completions"
const MODEL = "openai/gpt-oss-120b"

var http_request: HTTPRequest
var api_key: String = ""
var is_requesting: bool = false

func _ready() -> void:
	api_key = OS.get_environment("GROQ_API_KEY")
	print("GROQ API KEY TERBACA: ", not api_key.is_empty())

	http_request = HTTPRequest.new()
	http_request.timeout = 60.0
	add_child(http_request)

	http_request.request_completed.connect(_on_request_completed)

	if api_key.is_empty():
		push_warning("GROQ_API_KEY belum ditemukan.")


func request_strategy(game_state: Dictionary) -> void:
	print("GROQ REQUEST DIPANGGIL")
	
	if is_requesting:
		print("GROQ MASIH REQUESTING")
		return

	if api_key.is_empty():
		request_failed.emit("API key Groq belum tersedia.")
		return

	if game_state.is_empty():
		request_failed.emit("Game state kosong.")
		return

	var system_prompt = """
You are the strategic AI coordinator of a multi-agent pursuit game.

Analyze the game state and provide instructions for Attacker and Tracker agents.

Rules:
- Attacker actions: CHASE, ATTACK, HOLD.
- Tracker actions: TRACK, HOLD.
- Use CHASE for Attacker when pursuing the Player.
- Use TRACK for Tracker when following the Player.
- Use HOLD when an agent should temporarily stop.
- Return JSON only, without markdown.

Required JSON format:
{
  "attacker_instruction": {
    "action": "CHASE"
  },
  "tracker_instruction": {
    "action": "TRACK"
  }
}
"""

	var messages = [
		{
			"role": "system",
			"content": system_prompt
		},
		{
			"role": "user",
			"content": JSON.stringify(game_state)
		}
	]

	var body = {
		"model": MODEL,
		"messages": messages,
		"temperature": 0.2,
		"max_completion_tokens": 800,
		"response_format": {
			"type": "json_object"
		}
	}

	var headers = [
		"Content-Type: application/json",
		"Authorization: Bearer " + api_key
	]

	var json_body = JSON.stringify(body)

	is_requesting = true
	
	print("SEBELUM HTTP REQUEST")
	var error = http_request.request(
		API_URL,
		headers,
		HTTPClient.METHOD_POST,
		json_body
	)
	print("GROQ HTTP REQUEST ERROR: ", error)
	
	print("SESUDAH HTTP REQUEST")

	if error != OK:
		is_requesting = false
		request_failed.emit("Gagal mengirim request HTTP: " + str(error))


func _on_request_completed(
	result: int,
	response_code: int,
	headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	is_requesting = false
	print("GROQ RESPONSE CODE: ", response_code)

	if result != HTTPRequest.RESULT_SUCCESS:
		request_failed.emit("Koneksi Groq gagal: " + str(result))
		return

	if response_code != 200:
		request_failed.emit(
			"Groq API HTTP Error: " + str(response_code)
			+ " | " + body.get_string_from_utf8()
		)
		return

	var response = JSON.parse_string(body.get_string_from_utf8())

	if not response is Dictionary:
		request_failed.emit("Respons Groq bukan JSON yang valid.")
		return

	var choices = response.get("choices", [])

	if choices.is_empty():
		request_failed.emit("Groq tidak mengembalikan pilihan keputusan.")
		return

	var content = choices[0].get("message", {}).get("content", "")

	var decision = JSON.parse_string(content)

	if not decision is Dictionary:
		request_failed.emit("Keputusan AI tidak memiliki format JSON yang valid.")
		return

	decision_received.emit(decision)

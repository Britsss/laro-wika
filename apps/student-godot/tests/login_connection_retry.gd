extends SceneTree

var _server := TCPServer.new()
var _failures := 0
var _finished := false
var _response: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _run() -> void:
	if _server.listen(0, "127.0.0.1") != OK:
		quit(1)
		return
	var backend = root.get_node("Backend")
	backend.publishable_key = "sb_publishable_local_fixture"
	var address := "127.0.0.1:%d" % _server.get_local_port()
	backend.base_url = "https://" + address
	_login(backend)
	var first := await _accept(2.0)
	var retry := await _accept(7.0)
	_check(first != null and retry != null, "A stalled TLS handshake should get one new connection attempt.")
	var extra := await _accept(7.0)
	_check(extra == null and _finished and _response.get("error", {}).get("code") == "network", "A second stalled handshake should report a network error.")

	_finished = false
	backend.base_url = "http://" + address
	_login(backend)
	var sent := await _accept(2.0)
	if sent == null:
		_check(false, "Login should connect to the local HTTP fixture.")
	else:
		var deadline := Time.get_ticks_msec() + 2000
		while sent.get_available_bytes() == 0 and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(sent.get_available_bytes() > 0, "Login should send its request to the local HTTP fixture.")
		await create_timer(5.5).timeout
		_check(not _finished and not _server.is_connection_available(), "A login awaiting a server response should stay on its original connection.")
		var body := '{"error":{"code":"credentials"}}'
		sent.put_data(("HTTP/1.1 400 Bad Request\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [body.length(), body]).to_utf8_buffer())
		deadline = Time.get_ticks_msec() + 2000
		while not _finished and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(_finished and _response.get("error", {}).get("code") == "credentials", "The delayed server error should reach the login flow.")
	_server.stop()
	if _failures == 0:
		print("Login connection retry checks passed")
	quit(1 if _failures else 0)

func _login(backend: Node) -> void:
	_response = await backend.login_student("fixture-student", "fixture-password")
	_finished = true

func _accept(timeout: float) -> StreamPeerTCP:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < deadline:
		if _server.is_connection_available():
			return _server.take_connection()
		if _finished:
			break
		await process_frame
	return null

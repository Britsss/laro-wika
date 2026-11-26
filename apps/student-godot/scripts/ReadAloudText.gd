extends RefCounted
## Pure passage and transcript comparison helpers. No learner data is persisted.

static func passages(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	# Treat newlines, tabs and repeated spaces consistently.
	var whitespace := RegEx.new()
	whitespace.compile("\\s+")
	var words := whitespace.sub(text.strip_edges(), " ", true).split(" ", false)
	var start := 0
	while start < words.size():
		var end := mini(start + 30, words.size())
		if end < words.size():
			for index in range(end - 1, start - 1, -1):
				if words[index].rstrip("\"'’”)]}").ends_with(".") or words[index].rstrip("\"'’”)]}").ends_with("!") or words[index].rstrip("\"'’”)]}").ends_with("?"):
					end = index + 1
					break
		result.append(" ".join(words.slice(start, end)))
		start = end
	return result

static func tokens(text: String) -> Array[String]:
	var matcher := RegEx.new()
	matcher.compile("[\\p{L}\\p{M}\\p{N}]+")
	var result: Array[String] = []
	for item in matcher.search_all(text.to_lower()):
		result.append(item.get_string())
	return result

static func compare(expected: String, heard: String) -> Array[Dictionary]:
	var a := tokens(expected)
	# Bound input from the recognition provider as well as the 30-word target.
	var b := tokens(heard.left(4096)).slice(0, 120)
	var costs: Array = []
	for i in range(a.size() + 1):
		var row: Array[int] = []
		row.resize(b.size() + 1)
		row[0] = i
		costs.append(row)
	for j in range(b.size() + 1):
		costs[0][j] = j
	for i in range(1, a.size() + 1):
		for j in range(1, b.size() + 1):
			costs[i][j] = mini(costs[i-1][j-1] + (0 if a[i-1] == b[j-1] else 1), mini(costs[i-1][j] + 1, costs[i][j-1] + 1))
	var aligned: Array[Dictionary] = []
	var i := a.size()
	var j := b.size()
	while i > 0 or j > 0:
		if i > 0 and j > 0 and costs[i][j] == costs[i-1][j-1] + (0 if a[i-1] == b[j-1] else 1):
			aligned.push_front({"kind":"matched" if a[i-1] == b[j-1] else "different", "expected":a[i-1], "heard":b[j-1]})
			i -= 1
			j -= 1
		elif i > 0 and costs[i][j] == costs[i-1][j] + 1:
			aligned.push_front({"kind":"missing", "expected":a[i-1], "heard":""})
			i -= 1
		else:
			aligned.push_front({"kind":"additional", "expected":"", "heard":b[j-1]})
			j -= 1
	return aligned

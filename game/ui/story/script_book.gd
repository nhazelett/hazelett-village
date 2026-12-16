extends RefCounted
## A local presentation overlay. Never change the host's script, story clock or save.
const DATA := "res://world/data/"
const NAMES := {"bramble":"Old Bramble","clem":"Clem Dooley","mayor":"Mayor Hale","hint":"Village guide"}
const MAX_CHARS := 340
var pages := {}
var lookup := {}
var tokens := RegEx.new()
var root := ""
var latest := {}
var history := {}
var by_template := []
var unreadable := 0

func _init(path: String) -> void:
	root = path
	tokens.compile("\\{[a-z_]+\\}")
	var b := read_data("chains/bramble")
	for i in b.arrival.size():
		add("arrival.%d"%i,1,"The first fire","bramble",b.arrival[i])
	for key in ["second","returning"]:
		add(key,1,"Other arrivals","bramble",b[key])
	for m in b.missions:
		for part in ["accept","accept_scaled","half","hint","roof_hint","bed_placed","done"]:
			if not m.has(part):
				continue
			var lines: Array = m[part] if m[part] is Array else [m[part]]
			for i in lines.size():
				add("%s.%s.%d"%[m.id,part,i],1,m.title,"bramble",lines[i],part.replace("_"," ").capitalize())
	for i in b.scene.lines.size():
		var cue: Array = b.scene.lines[i]
		var duration := float(b.scene.lines[i+1][0])-float(cue[0]) if i+1<b.scene.lines.size() else 0.0
		add("wagon.%d"%i,1,"Clem's arrival",cue[1],cue[2],"Wagon scene",duration)
	for who in b.idle:
		for i in b.idle[who].size():
			add("idle.%s.%d"%[who,i],1,"By the fire",who,b.idle[who][i])
	var mayor := read_data("mayor_morning")
	for i in mayor.speech.size():
		var original: String = mayor.speech[i][1]
		add("welcome.%d"%i,2,"Hale's welcome","mayor",original,"Town square",maxf(2.0,original.length()/15.0))
	for i in mayor.idle.size():
		add("mayor.idle.%d"%i,2,"Around town","mayor",mayor.idle[i])
	add("mayor.returning",2,"Around town","mayor",mayor.returning)
	add("mayor.complete",2,"Homestead flag","mayor",mayor.complete)
	add("wall.ask",2,"Hale's cottage","mayor","My first cottage! Every time I reach for a nail, the wall tips. Could you hold it steady?")
	add("wall.thanks",2,"Hale's cottage","mayor","It's standing! Baxter, we've got a wall!")
	add("mayor.tomorrow",2,"The letter","mayor","And tomorrow, my friends, we build the finest little town this side of the... of the...")
	var greetings := {"clem.bramble":"Morning, Bramble. Don't you dare tune without me.","mayor.bramble":"Bramble! Splendid day for it, whatever it turns out to be!","mayor.clem":"Clem! I was just telling Baxter how lucky we are to have you."}
	for pair: String in greetings:
		add("hello."+pair,2,"Passing greetings",pair.get_slice(".",0),greetings[pair])
	for who in ["tobin","wren"]:
		var script := read_data("chains/"+who)
		var scenes := {"soot":"The lost glove","trio":"By the forge","gift":"The gift","entrance":"The trail sign","why_tracks":"The trail sign","tracks":"The trail sign","found_hare":"The hare","lead_on":"The hare","glade":"The glade","letter":"Hazel's letter"}
		for key in scenes:
			if script.get("lines",{}).has(key):
				var row: Dictionary = script.lines[key]
				add(who+"."+key,int(script.order),scenes[key],row.speaker,row.text)
	refresh()

func read_data(id: String) -> Dictionary:
	var file := DATA+id+".json"
	return JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else {}

func add(id: String,day: int,scene: String,who: String,base: String,cue := "",seconds := 0.0) -> void:
	pages[id] = {"id":id,"day":day,"scene":scene,"speaker":NAMES.get(who.to_lower(),who),"base":base,"cue":cue,"seconds":seconds}
	lookup[base] = id
	if "{" in base:
		by_template.append(id)

func markers(line: String) -> Array:
	var result := []
	for part in tokens.search_all(line):
		result.append(part.get_string())
	result.sort()
	return result

func problem(id: String,line: String) -> String:
	if not pages.has(id):
		return "Unknown scene"
	if line.strip_edges().is_empty():
		return "Write a line or restore the original."
	if line.length()>MAX_CHARS:
		return "Shorten the line to %d characters."%MAX_CHARS
	if "\n" in line or "\r" in line:
		return "Use one paragraph. The game wraps it for you."
	var required := markers(pages[id].base)
	var plain := tokens.sub(line,"",true)
	if "{" in plain or "}" in plain or markers(line)!=required:
		return "Keep exactly these tags  "+"  ".join(required) if required else "Remove the extra braces."
	return ""

func text(id: String) -> String:
	if not pages.has(id):
		return ""
	var row: Dictionary = latest.get(id,{})
	return str(row.text) if row.get("original","")==pages[id].base else str(pages[id].base)

func changed(id: String) -> bool:
	return pages.has(id) and text(id)!=pages[id].base

func revision(id: String) -> String:
	return str(latest.get(id,{}).get("revision",""))

func refresh() -> bool:
	var names := DirAccess.get_files_at(root) if DirAccess.dir_exists_absolute(root) else PackedStringArray()
	names.sort()
	var updated := false
	for name in names:
		if not name.ends_with(".json") or history.has(name):
			continue
		var row = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(name)))
		if not (row is Dictionary and row.get("schema")==1 and row.get("revision")==name and pages.has(row.get("id")) and row.get("text") is String and row.get("original") is String):
			unreadable += 1
			history[name] = {}
			continue
		var id: String = row.id
		if row.original==pages[id].base and problem(id,row.text)!="":
			unreadable += 1
			history[name] = {}
			continue
		history[name] = row
		if revision(id)<name:
			latest[id] = row
			updated = true
	return updated

func write_file(path: String,row: Dictionary) -> bool:
	var tmp := path+".writing"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(row,"  ",false))
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	return ok and not FileAccess.file_exists(path) and DirAccess.rename_absolute(tmp,path)==OK

func save(id: String,words: String,expected: String) -> String:
	var line := words.strip_edges()
	var issue := problem(id,words)
	if issue!="":
		return issue
	if DirAccess.make_dir_recursive_absolute(root)!=OK:
		return "Can't open the writing folder. Your text is still here."
	refresh()
	if expected!=revision(id):
		return "Newer draft found. Copy your words, then reload the line."
	if line==text(id) and latest.get(id,{}).get("original",pages[id].base)==pages[id].base:
		return ""
	var number := maxi(int(Time.get_unix_time_from_system()*1000),int(revision(id).get_slice("-",0))+1)
	var name := "%016d-%d-%d.json"%[number,OS.get_process_id(),Time.get_ticks_usec()]
	var row := {"schema":1,"event":"story_line_saved","revision":name,"id":id,"original":pages[id].base,"text":line,"previous":expected}
	if not write_file(root.path_join(name),row):
		return "Couldn't save. Your text is still here."
	history[name] = row
	latest[id] = row
	return ""

func export_draft() -> String:
	var out := root.get_base_dir().path_join("Exports")
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		return ""
	var changes := []
	for id in pages:
		if changed(id) or latest.get(id,{}).get("original",pages[id].base)!=pages[id].base:
			var row: Dictionary = latest[id]
			var page: Dictionary = pages[id]
			changes.append({"id":id,"day":page.day,"scene":page.scene,"speaker":page.speaker,"original":row.original,"text":row.text})
	var path := out.path_join("Village-dialogue-%d-%d.json"%[int(Time.get_unix_time_from_system()),Time.get_ticks_usec()])
	return path if write_file(path,{"schema":1,"changes":changes}) else ""

# Match only complete stock lines. Facts come from the host, never a draft.
func identify(words: String) -> Dictionary:
	if lookup.has(words):
		return {"id":lookup[words],"facts":{}}
	for id in by_template:
		var base: String = pages[id].base
		var tags := markers(base)
		if tags.size()!=1:
			continue
		var parts := base.split(tags[0])
		if words.begins_with(parts[0]) and words.ends_with(parts[1]) and words.length()>parts[0].length()+parts[1].length():
			var value := words.substr(parts[0].length(),words.length()-parts[0].length()-parts[1].length())
			return {"id":id,"facts":{tags[0].trim_prefix("{").trim_suffix("}"):value}}
	return {}

func render(match_line: Dictionary,fallback: String) -> String:
	if match_line.is_empty() or not changed(match_line.id):
		return fallback
	var words := text(match_line.id)
	var facts: Dictionary = match_line.facts
	if "{first_wood}" in words:
		var kept := PackedStringArray()
		var sentences := words.split(". ",false)
		for i in sentences.size():
			var sentence := sentences[i]
			if ("{first_wood}" in sentence and not facts.has("first_wood")) or ("{lamplighter}" in sentence and not facts.has("lamplighter")):
				continue
			kept.append(sentence+("." if i+1<sentences.size() else ""))
		words = " ".join(kept)
	var result := words.format(facts)
	return fallback if "{" in result or result.is_empty() else result

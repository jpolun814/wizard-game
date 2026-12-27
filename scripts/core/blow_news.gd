class_name BlowNews
extends RefCounted

## Under the dedicated server every blow is struck on the server, which writes no match log: the
## people a blow concerns are told of it, for theirs (#446). Each gets what the log of a match
## between friends has, the blows their wizard took and struck, and no more of anyone else than
## they are being shown (see Interest): a log on their machine counts as told to them.


## Tells the people whose wizards took or struck this blow.
static func send(victim: Wizard, striker: Wizard, with_class: String, amount: float) -> void:
	if not (Net.server_drives and Net.is_host()) or not Interest.shared(victim):
		return
	for word: Array in words(victim, striker, with_class, amount):
		var person: Wizard = word[0]
		if person.peer != Net.my_id() and Net.is_here(person.peer):
			person.callv(&"rpc_id", [person.peer, &"_log_blow"] + word[1])


## Who is told of this blow and in what words, once each: [their wizard, what _log_blow takes].
static func words(victim: Wizard, striker: Wizard, with_class: String, amount: float) -> Array:
	var theirs: Array[Wizard] = [victim]
	if striker != null and striker != victim:
		theirs.append(striker)
	var out := []
	for person: Wizard in theirs:
		if person.peer == 0:
			continue  # (a brain's: nobody keeps a log for it)
		var own := person == victim
		var names_victim := own or Net.interest.tells(person.peer, victim)
		var names_striker := (striker != null
			and (person == striker or Net.interest.tells(person.peer, striker)))
		out.append([person, [String(victim.name) if names_victim else "",
			String(striker.name) if names_striker else "", with_class, amount,
			# (a rival's stamina is private there, seen or not: see WizardNet.share)
			victim.max_stamina if own else null]])
	return out

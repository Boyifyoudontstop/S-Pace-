extends RefCounted
## The things that happen between stops. Each asks one real question; every choice states its price, and one is always free.
## Choice keys: cost, gain, lose (clamped at nothing), dose, health, obs, text, and maybe {odds, good, bad} settled by a roll.

const EVENTS := {
	"pipe": {"sun": [0.0, 0.2], "title": "Tapping in the wall",
		"text": "The water line is freezing, one inch at a time. It taps as it goes. I counted the taps, for company.",
		"choices": [
			{"label": "Warm the line through", "cost": {"heat": 8.0}, "text": "The tapping has stopped. I rather miss it."},
			{"label": "Let that stretch freeze", "lose": {"water": 4.0}, "text": "The line has split. We are short four measures of water and one tap."}]},
	"voice": {"sun": [0.0, 1.0], "title": "Somebody reading the weather",
		"text": "A very old relay is still talking. I can bring it in clearly, but the receiver is a hungry thing.",
		"choices": [
			{"label": "Listen to all of it", "cost": {"charge": 10.0}, "obs": "passage_voice", "health": 10.0, "text": "Light winds, it said, and a fine evening. I have written it down."},
			{"label": "Save the battery", "text": "Quite right. It will still be talking when we are gone."}]},
	"hole": {"sun": [0.0, 1.0], "title": "A very small hole",
		"text": "Something the size of a grain of rice has gone in one side and out the other. It did not stop to apologise.",
		"choices": [
			{"label": "Patch it with suit cloth", "cost": {"cloth": 1.0}, "text": "A neat patch. Your grandmother would find fault with it, but it holds."},
			{"label": "Bolt scrap over it", "cost": {"scrap": 2.0}, "lose": {"air": 3.0}, "text": "Ugly, and tight as a drum."},
			{"label": "Stuff it with whatever is near", "lose": {"air": 12.0}, "text": "It took both your socks and a good deal of our air."}]},
	"drum": {"sun": [0.0, 1.0], "title": "A drum, tumbling",
		"text": "There is a cargo drum off to the left, going our way. It could be supper. It could be paint.",
		"choices": [
			{"label": "Burn a little and go after it", "cost": {"propellant": 5.0}, "maybe": {"odds": 0.7,
				"good": {"gain": {"food": 3.0, "water": 4.0}, "text": "Tinned peaches, best before a year I do not wish to discuss. And the water they came with."},
				"bad": {"gain": {"scrap": 3.0}, "text": "Paint. Forty years dry. The drum itself is decent scrap."}}},
			{"label": "Wave it goodbye", "text": "I waved also. I used a lamp."}]},
	"rider": {"sun": [0.0, 0.6], "title": "Something is asleep on the hull",
		"text": "It is small and round and it has settled against our warmest plate. It is not doing any harm. It is doing some snoring.",
		"choices": [
			{"label": "Let it ride along", "lose": {"heat": 7.0}, "obs": "passage_rider", "health": 8.0, "text": "It left on its own this morning, and left the plate very clean."},
			{"label": "Knock until it moves on", "text": "It looked at us for some time before it went."}]},
	"cake": {"sun": [0.0, 1.0], "title": "By my calendar",
		"text": "By my calendar it is your birthday. My calendar has been wet, but I am nearly sure.",
		"choices": [
			{"label": "Bake the cake", "cost": {"food": 1.0, "heat": 2.0}, "health": 25.0, "text": "I sang. You were kind about it."},
			{"label": "Spend the day on the crank", "gain": {"charge": 9.0}, "text": "A sensible birthday. The battery sends its regards."}]},
	"stars": {"sun": [0.0, 1.0], "title": "We disagree",
		"text": "I say we are a hair to the left. You say a hair to the right. One of us was built for this.",
		"choices": [
			{"label": "Do it the computer's way", "cost": {"propellant": 3.0}, "text": "Thank you. We were exactly a hair to the left, and I shall say no more about it."},
			{"label": "Take a star sight by hand", "obs": "passage_stars", "maybe": {"odds": 0.6,
				"good": {"text": "You were right. I have checked it four times. I am checking it again."},
				"bad": {"lose": {"propellant": 6.0}, "text": "You were not right. But you will be next time, and we are back on the line."}}}]},
	"dust": {"sun": [0.1, 1.0], "title": "A stream of dust",
		"text": "Ahead is what a comet left behind. It is thin and pretty, and it is going very much faster than we are.",
		"choices": [
			{"label": "Climb over it", "cost": {"propellant": 7.0}, "text": "We went over. It glittered underneath us for an hour."},
			{"label": "Go straight through", "maybe": {"odds": 0.55,
				"good": {"gain": {"silicate": 3.0}, "text": "It sounded like rain. I have swept some up. It may be useful."},
				"bad": {"lose": {"air": 9.0, "charge": 5.0}, "text": "It sounded like rain, and then like hail. Two seams want sealing. I have sealed them."}}}]},
	"flare": {"sun": [0.25, 1.0], "title": "The Sun has cleared its throat",
		"text": "A flare is coming. We have eight minutes, which is how long the light takes. The rest of it is slower and worse.",
		"choices": [
			{"label": "Crouch behind the water tank", "lose": {"charge": 6.0}, "dose": 4.0, "obs": "passage_flare", "text": "You may come out now. The tank is a little warm and you are quite all right."},
			{"label": "Stay up and fill the battery", "gain": {"charge": 22.0}, "dose": 24.0, "text": "The needles went right round. The battery is delighted. You had better sit down."}]},
	"glare": {"sun": [0.4, 1.0], "title": "Too much of a good thing",
		"text": "The sunward side is hot enough to fry an egg, and we have no egg. I should like to turn us about.",
		"choices": [
			{"label": "Roll slowly, all the way", "cost": {"propellant": 4.0}, "lose": {"heat": 14.0}, "text": "Round and round, like a chop on a spit. Much cooler."},
			{"label": "Sit on the shady side", "gain": {"heat": 12.0}, "text": "Snug. A little too snug. Keep an eye on the thermometer."}]},
}

static func fits(id: String, sun: float) -> bool:
	var r: Array = EVENTS[id]["sun"]
	return sun >= float(r[0]) and sun <= float(r[1])

static func affordable(st: Dictionary, choice: Dictionary) -> bool:
	return Voyage.has_res(st, choice.get("cost", {}))

## One or two events for a leg, not met before on this journey while new ones remain.
static func pick(st: Dictionary, met: Array, sun: float) -> Array:
	var fresh: Array = []
	var all: Array = []
	for id in EVENTS:
		if fits(id, sun):
			all.append(id)
			if not met.has(id):
				fresh.append(id)
	var pool: Array = fresh if not fresh.is_empty() else all
	var n := mini(pool.size(), 2 if Voyage.roll(st, "events") > 0.35 else 1)
	var out: Array = []
	var at: Array = [0.3, 0.68] if n == 2 else [0.45]
	for i in n:
		var k: int = mini(int(Voyage.roll(st, "event") * pool.size()), pool.size() - 1)
		out.append({"id": pool[k], "at": at[i], "choice": -1, "text": ""})
		met.append(pool[k])
		pool.remove_at(k)
	return out

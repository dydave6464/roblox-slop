-- The codes players can type in. Write them in capitals, without spaces, at most 40 letters.
-- reward: see Rewards. from, to: optional times (os.time, so `os.time({ year = 2027, month = 1, day = 1 })`);
-- a code is over once `to` has come. Do not use an old code again: whoever had it gets nothing.
return {
	WINGS = { reward = { minutes = 10, auraPoints = 50 } },
}

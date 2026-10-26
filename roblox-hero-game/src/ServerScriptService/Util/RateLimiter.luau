-- Ограничение частоты запросов (token bucket) для каждого игрока и каждого Remote.

local Players = game:GetService("Players")

local RateLimiter = {}

local buckets = {} -- [player] = { [key] = { tokens, last } }

-- true = запрос разрешён
function RateLimiter.check(player, key, rate, burst)
	rate = rate or 5
	burst = burst or 10
	local now = os.clock()

	local playerBuckets = buckets[player]
	if not playerBuckets then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end

	local bucket = playerBuckets[key]
	if not bucket then
		bucket = { tokens = burst, last = now }
		playerBuckets[key] = bucket
	end

	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * rate)
	bucket.last = now

	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

Players.PlayerRemoving:Connect(function(player)
	buckets[player] = nil
end)

return RateLimiter

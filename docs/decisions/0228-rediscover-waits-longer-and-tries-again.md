# 0228. Rediscover waits longer and tries again

- **Date:** 2026-11-30
- **Status:** accepted
- **See also:** [0206](0206-rediscover.md) (Rediscover)

## Context

The owner (2026-11-30): "in the rediscover tab, make it so the timeout for connecting to
music-recommender is longer, and will auto-retry a couple times if it doesn't find it." The
day's read used the usual timeout and failed once with "didn't answer" when the service was
slow to load its scores, or the Mac had just woken and hadn't found the network yet.

## Decision

**The day's read waits 30 s** (`rediscoverTimeoutSeconds`), as the profile and seed-list
routes have their own constants. The service answers at once from scores it has, so more
than 30 s means it isn't there, not that it's busy.

**It tries up to 3 times, 3 s apart,** only when the error is `unreachable` (refused, failed,
timed out, a system error). Any answer is final: an HTTP status, a refusal, a bad body, a
refused token, and an address off the subnet, which a wait doesn't change. While it tries,
`isReading` holds and the header says "Still trying to reach music-recommender (try 2 of
3)…", so no error shows between tries. The wait is injected, so tests don't sleep.

**Not Now and its undo are tried once.** A request that timed out may have been applied, and
a second try would then show the album return or a mark vanish; the day's read changes
nothing.

## Alternatives considered

- **Retrying in `RecommenderClient`.** Rejected: every route would retry, including the ones
  that change state.
- **A longer wait only for connecting.** `LocalHTTPClient` has one timeout for the whole
  call; splitting it would touch every caller.

## Consequences

- A service that is down shows its error after at most three timeouts and two waits; a
  refused connection shows it after about 6 s.

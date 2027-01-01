# Account service

**The large pattern:** one small service knows who people are. A world's server never asks it about a person: the
person's browser fetches a short signed statement for that world and that join, and the server checks it against the
service's published keys. Each stranger's world gets a different id for the same person.

Checked on `origin/master` on 1 Jan 2027, by reading the code; nothing was built or run. Much of the identity design is
still recorded as open or deferred in [The person](../design/person.md); this note says what is built and does not
decide it.

## What it is

A separate program (`accountservice\`), HTTP on this machine's loopback address only, over a library (`accounts\`)
that keeps everything in one SQLite file. One actor, `AccountStore`, owns the opened database and runs each operation
whole (`accounts\src\store.cone`).

## Who talks to it

- **The browser**, through its `Signer` actor (`pegasus\src\signin.cone`): signing in by an emailed code, refreshing,
  profiles, and asking for a world's statement. A headset shows a code that the person types on the service's page.
- **The person's web browser**: the activation page, the invitation page and the owner's approval page.
- **A world's server** reads only the public keys, given to it as a file (`pegasus-server --account-keys`).

## What it owns and keeps

- Accounts (email, display name), and the ways in to each.
- Profiles: a name, an age band and, when given, a date of birth; invitations and hand-overs of a profile; the
  holder's profile code.
- Sign-in codes and refresh tokens (as hashes), device codes, and the counts that limit how often codes are asked for.
- Whether the owner has approved an account, when the service is run that way.
- Its signing key and the secret from which each world's id for a person is made.

## What a statement says

This world, this join's nonce, the person's id for the world, the profile's name and age band, whether the person is
young or was invited, and an expiry five minutes on. Our own worlds, listed in a file, share one id for a person. A
guest needs no service: the browser signs the statement with a key kept on the device.

## Open

- The service speaks no TLS itself, and the browser reaches it by plain HTTP unless given another address. How a
  deployed one is fronted is not recorded in this repository.
- Recovery of an account beyond the email code, and a second factor, are not built.

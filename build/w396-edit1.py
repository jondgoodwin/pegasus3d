# W396 step 1: the accounts package edits (approvals, gate, notices, admin, sign-out-others). Run once from the worktree root:
#   python build/w396-edit1.py        (then compile: congo build in accounts; fix any Cone syntax slip; MemEngine in tests still to do)
import sys
def load(p):
    s = open(p, encoding='utf-8', newline='').read()
    return s.replace('\r\n', '\n'), '\r\n' in s
def save(p, s, crlf):
    open(p, 'w', encoding='utf-8', newline='').write(s.replace('\n', '\r\n') if crlf else s)
def rep(s, a, b):
    assert a in s, a
    return s.replace(a, b, 1)

p = 'accounts/src/accounts.cone'
s, crlf = load(p)
s = rep(s, 'const REFRESH_LIFE = 7776000i64;        // 90 days', 'const REFRESH_LIFE = 31536000i64;       // 365 days (W396), renewed at each use')
s = rep(s, 'const STATEMENT_LIFE = 300i64;', '''const STATEMENT_LIFE = 300i64;
const NOT_READY = "not_ready";           // the refusal of a statement to an account the owner has not approved (W396)
const OWNER_MAILS_PER_HOUR = 10i64;     // registration mails to the owner in any hour; the rest go in one digest''')
s = rep(s, '''pub alias Profiles = List[Profile];
''', '''pub alias Profiles = List[Profile];

/// An account's answer from the owner (W396)
pub struct Pending {
  pub email: String;
  pub at: i64;                      // seconds since 1970: when the account was registered or last answered
  pub state: String;                // pending, approved or refused
}

pub alias Pendings = List[Pending];

/// What the owner's page shows: the token its buttons carry, and the accounts waiting
pub struct AdminView {
  pub csrf: String;
  pub pending: Pendings;
}

/// One mail the service should send (W396): "registered" (to the owner), "digest" (to the owner), or "approved" (to the person)
pub struct Notice {
  pub kind: String;
  pub address: String;              // registered, approved: the person's address
  pub at: i64;
  pub count: i64;                   // digest: how many registrations
  pub addresses: String;            // digest: their addresses, one a line
}

pub alias Notices = List[Notice];
''')
s = rep(s, '''  lockLogN: u8;                     // log2 of the scrypt cost for a new profile code (tests lower it)
''', '''  lockLogN: u8;                     // log2 of the scrypt cost for a new profile code (tests lower it)
  approvedOnly: bool;               // W396: only the owner's account and approved ones are given statements
  owner: String;                    // the owner's address (from the service's config)
''')
s = rep(s, 'DEFAULT_MAIL_CAP, false, false, List[String](), LOCK_LOG_N))', 'DEFAULT_MAIL_CAP, false, false, List[String](), LOCK_LOG_N, false, String()))')
s = rep(s, '''    let today = engine.run(Query.AsksSince, &with1(Value.int(now - DAY)))?;
    if today[0usize][0usize].asInt() >= mailCap {''', '''    let today = engine.run(Query.AsksSince, &with1(Value.int(now - DAY)))?;
    let others = self.mailsToday(now)?;
    if today[0usize][0usize].asInt() + others >= mailCap {''')
s = rep(s, '''    _ = self.insertProfile(id.view(), firstAlias(name.view()).view(), "", true, now)?;
    Ok[List[u8], AnyError](id)''', '''    _ = self.insertProfile(id.view(), firstAlias(name.view()).view(), "", true, now)?;
    if approvedOnly {
      let isOwner = mail == owner.view();
      let state = if isOwner { "approved" } else { "pending" };
      let by = if isOwner { "owner" } else { "" };
      _ = engine.run(Query.ApprovalPut, &with4(Value.blob(id.view()), Value.text(state), Value.int(now), Value.text(by)))?;
      if !isOwner { _ = engine.run(Query.NoteInsert, &with4(Value.text("registered"), Value.text(mail), Value.int(now), Value.int(0i64)))?; }
    }
    Ok[List[u8], AnyError](id)''')
s = rep(s, '''    let who = self.bearer(access, now)?;
    // a world that is not ours''', '''    let who = self.bearer(access, now)?;
    if !self.isApproved(who.account.view())? { return refusal[String](NOT_READY); } // CHECK:approved
    // a world that is not ours''')
block = '''  // ---- The closed door (W396) ----

  /// Closes the door: from now only the owner's account and approved accounts are given statements. An account that has no answer
  /// yet starts pending (the owner's, approved). Answers how many were found without one.
  pub fn setApprovedOnly(self: &uni, ownerEmail: &str, now: i64) Result[usize, AnyError] {
    let mail = match cleanEmail(ownerEmail) { case let Some(m) { m } case is None[String] { return refusal[usize]("--owner needs an email address"); } };
    approvedOnly = true;
    owner = mail;
    engine.begin()?;
    let out = self.seedApprovals(now);
    self.finish[usize](out)
  }

  fn seedApprovals(self: &uni, now: i64) Result[usize, AnyError] {
    var none = List[Value]();
    let all = engine.run(Query.AccountsAll, &none)?;
    var n = 0usize;
    var i = 0usize;
    while i < all.len() {
      let id = all[i][0usize].asBlob();
      let had = engine.run(Query.ApprovalGet, &with1(Value.blob(id.view())))?;
      if had.len() == 0usize {
        let isOwner = all[i][1usize].asText().view() == owner.view();
        let state = if isOwner { "approved" } else { "pending" };
        let by = if isOwner { "owner" } else { "" };
        _ = engine.run(Query.ApprovalPut, &with4(Value.blob(id.view()), Value.text(state), Value.int(now), Value.text(by)))?;
        n = n + 1usize;
      }
      i = i + 1usize;
    }
    Ok[usize, AnyError](n)
  }

  // True when the door is open, or the account is the owner's or approved
  fn isApproved(self: &uni, account: &Array[u8]) Result[bool, AnyError] {
    if !approvedOnly { return Ok[bool, AnyError](true); }
    let mail = engine.run(Query.AccountEmail, &with1(Value.blob(account)))?;
    if mail.len() > 0usize && mail[0usize][0usize].asText().view() == owner.view() { return Ok[bool, AnyError](true); }
    let rows = engine.run(Query.ApprovalGet, &with1(Value.blob(account)))?;
    Ok[bool, AnyError](rows.len() > 0usize && rows[0usize][0usize].asText().view() == "approved")
  }

  // Mails of the door counted against the daily cap, with the codes
  fn mailsToday(self: &uni, now: i64) Result[i64, AnyError] {
    let a = engine.run(Query.MailsSince, &with2(Value.text("owner"), Value.int(now - DAY)))?;
    let b = engine.run(Query.MailsSince, &with2(Value.text("approved"), Value.int(now - DAY)))?;
    Ok[i64, AnyError](a[0usize][0usize].asInt() + b[0usize][0usize].asInt())
  }

  /// The accounts with an answer ('onlyPending': those waiting), as registered or last answered
  pub fn approvalsList(self: &uni, onlyPending: bool) Result[Pendings, AnyError] {
    var none = List[Value]();
    let rows = engine.run(Query.ApprovalsAll, &none)?;
    var out = Pendings();
    var i = 0usize;
    while i < rows.len() {
      let state = rows[i][1usize].asText();
      if !onlyPending || state.view() == "pending" {
        let mail = engine.run(Query.AccountEmail, &with1(Value.blob(rows[i][0usize].asBlob().view())))?;
        if mail.len() > 0usize { out.push(Pending(mail[0usize][0usize].asText(), rows[i][2usize].asInt(), state)); }
      }
      i = i + 1usize;
    }
    Ok[Pendings, AnyError](out)
  }

  /// The owner (the command, or the page's buttons) answers an account: 'state' is "approved" or "refused". True when the answer
  /// changed it; a change to approved queues the "You can come in now" mail.
  pub fn setApproval(self: &uni, email: &str, state: &str, by: &str, now: i64) Result[bool, AnyError] {
    engine.begin()?;
    let out = self.putApproval(email, state, by, now);
    self.finish[bool](out)
  }

  fn putApproval(self: &uni, email: &str, state: &str, by: &str, now: i64) Result[bool, AnyError] {
    if state != "approved" && state != "refused" { return refusal[bool]("an answer is approved or refused"); }
    let mail = match cleanEmail(email) { case let Some(m) { m } case is None[String] { return refusal[bool]("that is not an email address"); } };
    let found = engine.run(Query.AccountByEmail, &with1(Value.text(mail.view())))?;
    if found.len() == 0usize { return refusal[bool]("no account has that address"); }
    let id = found[0usize][0usize].asBlob();
    let had = engine.run(Query.ApprovalGet, &with1(Value.blob(id.view())))?;
    if had.len() > 0usize && had[0usize][0usize].asText().view() == state { return Ok[bool, AnyError](false); }
    _ = engine.run(Query.ApprovalPut, &with4(Value.blob(id.view()), Value.text(state), Value.int(now), Value.text(by)))?;
    if state == "approved" { _ = engine.run(Query.NoteInsert, &with4(Value.text("approved"), Value.text(mail.view()), Value.int(now), Value.int(0i64)))?; }
    Ok[bool, AnyError](true)
  }

  // The owner's account, from an access token of the holder; anyone else is refused (the page then answers 404)
  fn ownerOf(self: &uni, access: &str, now: i64) Result[List[u8], AnyError] {
    let account = self.holderOf(access, now)?;
    if !approvedOnly { return refusal[List[u8]]("not found"); }
    let mail = engine.run(Query.AccountEmail, &with1(Value.blob(account.view())))?;
    if mail.len() == 0usize || mail[0usize][0usize].asText().view() != owner.view() { return refusal[List[u8]]("not found"); }
    Ok[List[u8], AnyError](account)
  }

  // The token a page's buttons carry: it belongs to the session, and only the service can make it
  fn csrfOf(self: &, access: &str) String {
    var t = b64u(secret.view());
    t.append(":csrf:");
    t.append(access);
    b64u(hashOf(t.view()).view())
  }

  /// The owner's page: who waits. Anyone but the owner is refused.
  pub fn adminView(self: &uni, access: &str, now: i64) Result[AdminView, AnyError] {
    _ = self.ownerOf(access, now)?; // CHECK:owner
    let list = self.approvalsList(true)?;
    Ok[AdminView, AnyError](AdminView(self.csrfOf(access), list))
  }

  /// The owner's button: approves or refuses 'email'. Needs the owner's session and the page's token.
  pub fn adminAnswer(self: &uni, access: &str, csrf: &str, email: &str, approve: bool, now: i64) Result[bool, AnyError] {
    _ = self.ownerOf(access, now)?; // CHECK:ownerpost
    if !constantTimeEq(hashOf(csrf).view(), hashOf(self.csrfOf(access).view()).view()) { return refusal[bool]("the page's token is wrong; reload the page"); } // CHECK:csrf
    let state = if approve { "approved" } else { "refused" };
    self.setApproval(email, state, "owner", now)
  }

  /// The mails to send now: each registration to the owner (at most 10 in an hour; the rest in one digest, sent when the hour has
  /// room), and "you can come in" to each person approved. What is returned is marked sent. The daily mail cap holds them back.
  pub fn takeNotices(self: &uni, now: i64) Result[Notices, AnyError] {
    if !approvedOnly { return Ok[Notices, AnyError](Notices()); }
    engine.begin()?;
    let out = self.makeNotices(now);
    self.finish[Notices](out)
  }

  fn makeNotices(self: &uni, now: i64) Result[Notices, AnyError] {
    var out = Notices();
    let asks = engine.run(Query.AsksSince, &with1(Value.int(now - DAY)))?;
    let others = self.mailsToday(now)?;
    var used = asks[0usize][0usize].asInt() + others;
    let hour = engine.run(Query.MailsSince, &with2(Value.text("owner"), Value.int(now - HOUR)))?;
    var room = OWNER_MAILS_PER_HOUR - hour[0usize][0usize].asInt();
    let queued = engine.run(Query.NotesIn, &with1(Value.int(0i64)))?;
    let heldRows = engine.run(Query.NotesIn, &with1(Value.int(3i64)))?;
    var held = heldRows.len() > 0usize;
    var i = 0usize;
    while i < queued.len() {
      let rowid = queued[i][0usize].asInt();
      let kind = queued[i][1usize].asText();
      let who = queued[i][2usize].asText();
      let at = queued[i][3usize].asInt();
      if used >= mailCap { capPending = true; }
      else if kind.view() == "approved" {
        out.push(Notice(kind, who, at, 0i64, String()));
        _ = engine.run(Query.NoteSet, &with2(Value.int(rowid), Value.int(1i64)))?;
        _ = engine.run(Query.MailInsert, &with2(Value.int(now), Value.text("approved")))?;
        used = used + 1i64;
      } else if room > 0i64 && !held {
        out.push(Notice(kind, who, at, 0i64, String()));
        _ = engine.run(Query.NoteSet, &with2(Value.int(rowid), Value.int(1i64)))?;
        _ = engine.run(Query.MailInsert, &with2(Value.int(now), Value.text("owner")))?;
        room = room - 1i64;
        used = used + 1i64;
      } else {
        _ = engine.run(Query.NoteSet, &with2(Value.int(rowid), Value.int(3i64)))?;
        held = true;
      }
      i = i + 1usize;
    }
    if held && room > 0i64 && used < mailCap {
      let rest = engine.run(Query.NotesIn, &with1(Value.int(3i64)))?;
      var lines = String();
      var k = 0usize;
      while k < rest.len() {
        lines.append(rest[k][2usize].asText().view());
        lines.append("\\n");
        _ = engine.run(Query.NoteSet, &with2(Value.int(rest[k][0usize].asInt()), Value.int(2i64)))?;
        k = k + 1usize;
      }
      out.push(Notice(String.from("digest"), String(), now, i64.from(rest.len()), lines));
      _ = engine.run(Query.MailInsert, &with2(Value.int(now), Value.text("owner")))?;
    }
    Ok[Notices, AnyError](out)
  }

  /// "Sign out my other devices": every refresh token of the holder's account but the caller's own ('mine') is revoked, the ones
  /// of a device grant or an invitation too. The statements already given run out within their 5 minutes.
  pub fn signOutOthers(self: &uni, access: &str, mine: &str, now: i64) Result[bool, AnyError] {
    let account = self.holderOf(access, now)?;
    let hash = hashOf(mine);
    let found = engine.run(Query.RefreshFind, &with1(Value.blob(hash.view())))?;
    if found.len() == 0usize { return refusal[bool]("the refresh token is not known"); }
    if !constantTimeEq(found[0usize][0usize].asBlob().view(), account.view()) || found[0usize][2usize].asInt() != 0i64 { return refusal[bool]("that is not this account's live sign-in"); }
    _ = engine.run(Query.RefreshRevokeOthers, &with2(Value.blob(account.view()), Value.blob(hash.view())))?; // CHECK:keepmine
    Ok[bool, AnyError](true)
  }

'''
s = rep(s, "  // A new refresh token and access token for the account; 'scope' not empty", block + "  // A new refresh token and access token for the account; 'scope' not empty")
save(p, s, crlf)

p = 'accounts/src/engine.cone'
s, crlf = load(p)
s = rep(s, '''  MissesSince;          // (client, since) -> count, oldest created
''', '''  MissesSince;          // (client, since) -> count, oldest created
  ApprovalGet;          // (account id) -> state: pending, approved or refused (no row: never answered)
  ApprovalPut;          // (account id, state, at, by): made or replaced
  ApprovalsAll;         // () -> account id, state, at, by
  AccountEmail;         // (account id) -> email
  AccountsAll;          // () -> id, email
  NoteInsert;           // (kind, address, at, state): a mail to send; state 0 queued, 1 sent, 2 sent in a digest, 3 held for the digest
  NotesIn;              // (state) -> rowid, kind, address, at: oldest first
  NoteSet;              // (rowid, state)
  MailInsert;           // (at, kind): a mail the door sent ("owner" or "approved")
  MailsSince;           // (kind, since) -> count
  RefreshRevokeOthers;  // (account id, token hash): every token of the account but that one is revoked, scoped ones too
''')
save(p, s, crlf)

p = 'accounts/src/sqliteengine.cone'
s, crlf = load(p)
s = rep(s, '''    case is MissesSince { "select count(*), coalesce(min(created), 0) from misses where client = ?1 and created > ?2" }
''', '''    case is MissesSince { "select count(*), coalesce(min(created), 0) from misses where client = ?1 and created > ?2" }
    case is ApprovalGet { "select state from approvals where account = ?1" }
    case is ApprovalPut { "insert or replace into approvals (account, state, at, by) values (?1, ?2, ?3, ?4)" }
    case is ApprovalsAll { "select account, state, at, by from approvals order by at, rowid" }
    case is AccountEmail { "select email from accounts where id = ?1" }
    case is AccountsAll { "select id, email from accounts order by created, rowid" }
    case is NoteInsert { "insert into notes (kind, address, at, state) values (?1, ?2, ?3, ?4)" }
    case is NotesIn { "select rowid, kind, address, at from notes where state = ?1 order by rowid" }
    case is NoteSet { "update notes set state = ?2 where rowid = ?1" }
    case is MailInsert { "insert into mails (at, kind) values (?1, ?2)" }
    case is MailsSince { "select count(*) from mails where kind = ?1 and at > ?2" }
    case is RefreshRevokeOthers { "update refresh set revoked = 1 where account_id = ?1 and token_hash <> ?2" }
''')
s = rep(s, '''    Ok[SqliteEngine, AnyError](SqliteEngine(db))''', '''    db.exec("create table if not exists approvals (account blob primary key, state text not null, at integer not null, by text not null)")?;
    db.exec("create table if not exists notes (kind text not null, address text not null, at integer not null, state integer not null default 0)")?;
    db.exec("create table if not exists mails (at integer not null, kind text not null)")?;
    Ok[SqliteEngine, AnyError](SqliteEngine(db))''')
save(p, s, crlf)

p = 'accounts/src/store.cone'
s, crlf = load(p)
s = rep(s, '''  pub async fn setFirstParty(''', '''  pub async fn adminView(self, access: String, now: i64) Result[AdminView, AnyError] { accounts.adminView(access.view(), now) }

  pub async fn adminAnswer(self, access: String, csrf: String, email: String, approve: bool, now: i64) Result[bool, AnyError] {
    accounts.adminAnswer(access.view(), csrf.view(), email.view(), approve, now)
  }

  pub async fn takeNotices(self, now: i64) Result[Notices, AnyError] { accounts.takeNotices(now) }

  pub async fn signOutOthers(self, access: String, mine: String, now: i64) Result[bool, AnyError] {
    accounts.signOutOthers(access.view(), mine.view(), now)
  }

  pub async fn approvalsList(self, onlyPending: bool) Result[Pendings, AnyError] { accounts.approvalsList(onlyPending) }

  pub async fn setApproval(self, email: String, state: String, by: String, now: i64) Result[bool, AnyError] {
    accounts.setApproval(email.view(), state.view(), by.view(), now)
  }

  pub async fn setFirstParty(''')
save(p, s, crlf)
print("w396 step 1 edits done")

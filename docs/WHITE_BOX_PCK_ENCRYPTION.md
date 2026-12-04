# White-box PCK encryption (Fast exports)

Status: **2026-12-03 — the authenticated streaming (V2) design is implemented in the
`4.8-rc1` patch stack** (the README's *Current state* row names the build identity of
the artifacts this source produces). The container is no longer stock Godot's
AES-256-CFB + MD5 form: the stack writes and reads its own **V2** layout — `GDE2`
signature, 64 KiB ciphertext chunks, one keyed GMAC tag per chunk, on-demand chunk
decode instead of whole-file buffering — for **both native and web Fast templates**
(§7). The V1/MD5 form is refused, so **templates and packs from older builds must be
re-exported** (§2, §3). The **per-export pack key is still baked into a white-box
AES-256 table network** compiled into the project's Fast template, so the exported
game never holds the pack key; the same tables now also key the GMAC tags and the
streaming CFB keystream. Re-ported from the 4.7.2 V2 stack on 2026-12-03 (git history:
`d0bcf08cea3` ported the white-box scheme to 4.8 on 2026-11-26; provenance in
`git show d0bcf08cea3:WEBGPU_HANDOFF.md`, section *PCK encryption — white-box
keystream*). The table network remains validated against the FIPS-197 AES-256 ECB
vector. **Verified 2026-12-03** on this port: a `tests=yes` editor build passes the
13-case / 492-assertion `FileAccessEncrypted` + `GHASH` + `EditorExportPreset` suite,
and two encrypted exports built from this stack — HTML5 Fast (`threads=no`) and macOS
Fast — each boot with a **V2 pack**, 0 plaintext resource paths, 0 occurrences of the
pack key in the shipped files, an O(1) encrypted-file open, and a whole 256 MiB
encrypted asset read back correctly (native ≈685 MiB/s through the worker pool, web
≈111 MiB/s synchronously). Numbers and recipes:
[Tests and verification](#9-tests-and-verification). **Update 2026-12-05
(`2b2630811a0`):** threaded web builds no longer decode loader-task reads serially — a
dedicated decode pool runs the parallel windows (§7) — measured on the TPS demo as
Play→level 3.87 s → 2.94 s (warm browser profile, threads=yes, encrypted V2 pack).

This document is engine reference material for the implementation as it exists in
the patch stack. The stack's current-state summary and build/export rules stay in the
top-level [README](../README.md).

## 1. What it is for, and what it does not do

HTML5 exports ship their resources as a `.pck` next to `godot.wasm`. Stock Godot
encrypts a PCK with a 256-bit key compiled into the export template, which normally
means one template build per key. The Fast export pipeline already builds a template
per project (Grit compiles the project's GDScript into it), so this stack uses a
**fresh random pack key for every export** and bakes that key into white-box lookup
tables inside that one template. The pack is encrypted with the same key. The
container is the stack's own **V2 authenticated-chunk format** (§7), which broke away
from stock Godot's MD5 form on 2026-12-03; it streams chunk by chunk at runtime and
carries a keyed GMAC tag on every 64 KiB of ciphertext, on **native and web Fast
templates alike**.

| threat | effect |
|---|---|
| static extraction from the shipped wasm/binary | no pack key exists as bytes or instruction immediates; only a masked, shuffled table network |
| process memory dump / breakpoint at the decode loop | the process holds the tables and, transiently, one 16-byte CFB keystream block plus the 64 KiB chunk being decoded (and, for a large read, the bounded decode windows); `script_encryption_key_get()` returns zeros in a white-box template |
| copying the PCK to another template / another export | fails — the tables are keyed to that export's pack key and the pack directory's GMAC tags do not verify |
| `strings`/`grep` over the pack | resource paths and scripts are not plaintext (`Encrypt Index` also encrypts the directory) |

Not protected (by design; see [Limits](#10-limits-of-the-obfuscation)):

* a determined analyst can reverse or emulate the table network — this is hardened
  obfuscation, not DRM;
* decrypted resources live in process memory **per chunk** while they are read, not as
  a whole-file plaintext copy; editor/plain engine builds with an explicit key keep the
  stock buffered whole-file form for dev tooling (§7);
* integrity is a **keyed per-chunk GMAC**, verified over the ciphertext before decryption
  — it catches corruption, template/pack mismatch, and tampering, reordering, dropping,
  splicing or truncating chunks, but it is not a signature/DRM and there is no whole-file
  hash inside the encrypted container any more (the MD5 V1 form was removed);
* the build machine sees the plaintext pack key during the export (`§8`);
* web builds have no debugger-detection hook, so anti-debug does nothing there.

## 2. The two keys

| key | source | role | present at runtime? |
|---|---|---|---|
| **user / script encryption key** (32 bytes, 64 hex) | preset *Encryption → Encryption Key*, or the `GODOT_SCRIPT_ENCRYPTION_KEY` environment variable (env wins) | seeds the table *encoding* and identifies the isolated build tree; **not** the key the pack is encrypted with | no — it is not compiled into a white-box template at all |
| **pack key** (32 random bytes) | generated per export by `CryptoCore::generate_random()` (OS CSPRNG) | encrypts the PCK; the same key is baked into the template's tables | no — only table-encoded |
| **white-box seed** (16 random bytes) | `GRIT_WB_SEED`, `secrets.token_hex(16)` per export | randomises table encodings/slot order so every export differs | n/a (not secret; affects table bytes only) |

**Format break — re-export templates *and* packs.** The on-disk container changed on
2026-12-03 from the stock MD5 (V1) form to the V2 authenticated-chunk form (§7). The
template and the pack it decrypts are a matched pair in either format, but V1 and V2
do not interoperate: a V2 template refuses a pack written before the port, and a V1
template cannot read a V2 pack. After updating the stack, **re-export**: do not pair
a warm `<project>/exports/*_fast.zip` (or an old staged editor) with a newly written
pack, and do not pair a new template with an old pack. The first export after the
update rebuilds both anyway.

The user key is still required and validated (64 hexadecimal characters) because the
stock exporter resolves it for the same env var the plugin repurposes, and because it
is part of the build identity; it is what the export dialog's header calls the
"Encryption Key". The export dialog keeps the stock **Generate Random Encryption Key**
button, which fills the field from `CryptoCore::generate_random()` (OS CSPRNG; not
reproducible — store the key if you need it again). The preset key itself is saved in
`.godot/export_credentials.cfg`, not in `export_presets.cfg`.

## 3. End-to-end export flow

```
preset (Encrypt Exported PCK, filters, user key)
  → GritExportPlugin::prepare_export / _generate_and_build       (patch 0001)
  → GritExportPlugin::_build_template
        generate random pack key, write key files, inject env
  → tools/grit_build.py <engine> <generated> ... <keys> keystream (patch 0007)
        profile tree keyed by build profile + engine id + user key
        child env: SCRIPT_AES256_ENCRYPTION_KEY (user), GRIT_PACK_KEY (pack), GRIT_WB_SEED
  → core/SCsub → core_builders.encryption_key_builder          (patch 0005)
        emits core/script_encryption_key.gen.cpp into the profile tree
  → SCons template build (Grit-generated code + engine)
  → template staged into the project (<project>/exports)
  → stock packer encrypts filtered files / directory with the pack key
  → GritExportPlugin::_export_end restores GODOT_SCRIPT_ENCRYPTION_KEY
```

Step by step, with the code that does each:

1. **Preset options.** The stock *Encryption* section is used as-is: `encrypt_pck`
   (*Encrypt Exported PCK*), `encrypt_directory` (*Encrypt Index (File Names and
   Info)*), include/exclude filters, key, IV seed. The stack adds two safety defaults:
   the export dialog fills an empty include filter with `*` when encryption is on
   (`ProjectExportDialog::_update_current_preset`, patch 0005), and the plugin does
   the same for paths that never open the dialog — CLI exports and Export All
   (`GritExportPlugin::_ensure_pck_encryption_filters`). Without a filter, stock
   Godot encrypts *nothing* and would silently ship a plaintext pack.
2. **Key resolution in the plugin** (`_build_template`): the user key is read from
   `GODOT_SCRIPT_ENCRYPTION_KEY` unless the plugin itself injected the export's pack
   key earlier in this export (`script_key_env_injected` / `previous_script_key_env`),
   then from the preset. It is stripped, lower-cased and validated as 64 hex
   characters; `encrypt_pck` with no key is an export error.
3. **Helper compatibility gate.** Before anything is built the helper source is
   scanned: it must contain `SCRIPT_AES256_ENCRYPTION_KEY` and `GRIT_WB_KEYSTREAM`
   (the marker that this helper knows the white-box form). An older toolchain is
   refused with an explicit "re-download the build tools" error instead of building a
   template that cannot decrypt its own pack. The retired "wrapped key" form is
   refused by the helper itself.
4. **Pack key generation.** If `encrypt_pck` is on, 32 bytes come from
   `CryptoCore::generate_random()`; the bytes are hex-encoded and the stack comment
   notes why there is no wrapping: *the template bakes this key into its tables and
   the pack is encrypted with the very same key, so there is nothing to unwrap*.
   The plugin sets `GODOT_SCRIPT_ENCRYPTION_KEY` to this pack key so the **stock**
   packer (`EditorExportPreset::resolve_script_encryption_key()` — env beats preset)
   encrypts with it, remembering the previous value. `data_key` is zeroed
   immediately after hex encoding.
5. **Key files.** `_build_template` writes, next to the generated sources:
   * `script_encryption_key.txt` — the user key (the helper passes it to SCons and
     uses it in the table seed);
   * `script_pack_key.txt` — the per-export pack key (`""` when encryption is off);
   * a leftover `script_wrapped_key.txt` from the retired form is deleted.
   These two files are how the keys reach the helper: `OS::execute()` does not
   inherit the editor environment, and the template build is a child process.
6. **Stale generated keys.** Before spawning the build, the plugin deletes
   `core/script_encryption_key.gen.cpp` in every `out/grit-profiles/*` tree
   (`_invalidate_generated_encryption_keys`). This is belt-and-braces for older build
   scripts that did not track the key values in the SCons command; it guarantees the
   template is relinked against *this* export's key. (A tree outside that directory,
   e.g. under a custom `GRIT_PROFILE_WORKDIR`, is still rebuilt correctly through the
   SCons value dependencies in step 8.)
7. **The build helper** (`tools/grit_build.py`) parses the key files, validates
   lengths and hex, refuses a wrapped-form caller, then picks the isolated profile
   tree. The tree hash is `sha256(build profile file ‖ engine_id)` plus:
   * `enc:<user key>` — a different user key gets a fresh tree (full rebuild);
   * `vm-only` when Grit is disabled.
   The pack key and seed deliberately do **not** enter the tree hash: they only
   change the generated key file, which SCons regenerates and relinks. The helper
   runs SCons with this child environment:
   `SCRIPT_AES256_ENCRYPTION_KEY=<user key>`, `GRIT_PACK_KEY=<pack key>`,
   `GRIT_WB_SEED=<32 hex chars>`; it announces "template will embed the project's
   script encryption key" / "template will decode the pack through its white-box
   keystream".
8. **Generated key file** (`core/SCsub` + `core/core_builders.py`). The SCons target
   is a `CommandNoCache` whose sources include `env.Value(encryption_key)`,
   `env.Value(wb_seed)` and `env.Value(pack_key)` — values, so SCons rebuilds the file
   when any of them changes, even though the file name does not. The generator emits
   the white-box form when a pack key is present, the split-share form otherwise
   (`§5`).
9. **Template install and packing.** The built template becomes the project's Fast
   template (`<project>/exports/web_fast.zip`, `macos_fast.zip`, …). The stock packer
   then writes the PCK through the stack's V2 writer (§7): files matching the
   include/exclude filters are encrypted individually, and the directory is encrypted
   if *Encrypt Index* is on; both use the pack key through the injected env var. Every
   encrypted body gets the authenticated-chunk header and its per-chunk GMAC tags, so
   a pack written here is unreadable by a pre-V2 template.
10. **Cleanup.** `GritExportPlugin::_export_end()` restores
    `GODOT_SCRIPT_ENCRYPTION_KEY` to its previous value (or unsets it) so the pack key
    cannot leak into the next export.

**Warning — this flow re-exports the pack in the new format.** The template build and
the pack write in the same export, so exporting once after the V2 port is enough to
get a matched V2 pair. Do not reuse a PCK from an earlier build with the new template,
or an older template with the new PCK: the format change is a hard break and the pack
either fails at the directory authentication check or its files fail at the first
read (§7). See the note in §2.

### Re-exporting in the same editor session

Every export has a new pack key, so the editor must resolve the override again for
the second export. Stock 4.8 caches the first resolution of
`EditorExportPreset::resolve_script_encryption_key()`, which would leave the second
pack encrypted with the first export's key while its template carries the second
key. The stack therefore re-reads an environment override on **every** call and only
caches the preset's own key (which `set_script_encryption_key()` already invalidates
when the preset changes). With that, exporting twice from one editor session is just
two normal exports: the second template is rebuilt for its own pack key and the
second pack is encrypted with it. The regression test is
`tests/editor/test_editor_export_preset_key.cpp`.

## 4. Scope: which exports get it

The white-box path lives in the **PCK reader/writer** and in the **per-project
template build**, so it is not tied to one platform. Any Fast preset whose template is
built by Grit can be encrypted: on macOS that is **HTML5 Fast** and **macOS Fast**, and
on Linux or Windows it is **HTML5 Fast** plus that host's **Linux Fast** /
**Windows Fast** preset. The V2 streaming decoder is the same C++ code in **web and
native** Fast templates: `threads=yes` web templates and native templates decode large
reads on the worker pool, and a `threads=no` web build decodes the same
windows synchronously on the calling thread (§7). The 4.8 white-box port and its
recorded verification were done on HTML5 Fast (the case the README calls out), and the
generated anti-debug prelude has hooks for macOS, Windows and Linux, which is what a
native Fast template needs. Stock (non-Fast) platforms are untouched: they keep
upstream Godot's compiled-in-key scheme.

Grit being disabled does not disable encryption: a VM-only preset builds its template
through the same helper with the same key files (`_prepare_vm` → `_build_template`),
so an encrypted VM export gets the same table network.

**Editor and plain engine builds** do not get the table network: they have no pack key
and receive the split-share form (`§5`), which keeps the stock editor behaviour
(built-in key, or an explicit decryption key supplied by tooling).

## 5. The generated key file

`core/object/script_language.h` declares the three symbols every build of the
generated file must supply:

```cpp
void script_encryption_key_get(uint8_t p_key[32]);                      // fills the key; zeroed in a white-box build
bool script_encryption_key_keystream_available();                       // true in a white-box build
bool script_encryption_key_encrypt_block(const uint8_t in[16], uint8_t out[16]);
```

### White-box form (pack key present)

The file contains `static const uint64_t grit_wb_t[272][256]` and
`static const uint16_t grit_wb_f[32][256]` plus the two slot maps, the block function,
and:

* `script_encryption_key_keystream_available()` returns `grit_tracing_allowed()`;
* `script_encryption_key_encrypt_block()` returns AES-256 block encryption of
  `p_in` under the pack key, computed only through the tables, and zeroes/returns
  false when a debugger is attached;
* `script_encryption_key_get()` **memsets zeros** — there is nothing to recover.

### Split-share form (no pack key)

Used by editor builds, keyless templates and plain engine builds. The key is rebuilt
at pack-open time from three random XOR shares, written byte by byte in a
build-shuffled order through a `volatile uint8_t *`, so no contiguous key array exists
in the data section. `script_encryption_key_keystream_available()` returns false and
the block provider zeroes its output, so the pack loader takes the key path.

### Anti-debug prelude

The prelude is emitted only in the white-box form (the split-share form has no
keystream provider to protect) and is compiled into the template:

| platform | hook |
|---|---|
| macOS | `ptrace(PT_DENY_ATTACH)` against future attaches, plus `sysctl(KERN_PROC_PID)` → `P_TRACED` for an already-traced process |
| Windows | `IsDebuggerPresent()` |
| Linux/BSD (not web) | `/proc/self/status` → `TracerPid` |
| anything else (including web) | no hook — tracing is "allowed" |

`grit_tracing_allowed()` caches the answer in a function-local `static` (the ptrace
call only takes effect once), so it is a one-time check rather than per-block work.
When tracing is detected the provider reports unavailable and the block function
zeroes/refuses its output; the pack loader then takes the zero-key fallback and the
V2 tag check fails, so **an encrypted pack does not open under a debugger** — the
intended outcome, not a bug.

### Why the file is rebuilt for every export

The per-export pack key and seed are SCons command values (`env.Value`), and the
target is `CommandNoCache`, so each export regenerates the file; the helper also
deletes any earlier generated key file in the profile trees before building, for
toolchains whose script predates the `env.Value` dependencies. Without this, a warm
tree would keep the previous export's tables, the pack would be encrypted with the new
key, and the template would fail the pack directory's GMAC check — the pack does not
load.

## 6. Table-network construction (`core/core_builders.py`)

### Seed

```python
seed = sha256(b"grit-wb-keystream:" + (wb_seed + user_key_hex + pack_key_hex).encode())
rng  = random.Random(seed)
```

It is derived from all three inputs, so the layout depends on the user key and the
per-export seed as well as the pack key — two exports never share tables.

### Shape

AES-256 encryption expressed as a Chow-style T-table network. Each **full round**'s
`ShiftRows + SubBytes + MixColumns` is folded into **four 32-bit tables per output
column** (16 tables per round); the four tables of a column are XORed into one encoded
output word, with the encoded round key riding on exactly one of the four. This turns
a round into **16 lookups instead of 64 byte lookups**.

| parameter | value |
|---|---:|
| AES rounds covered by T-tables (full rounds) | 13 |
| real T-tables (`13 × 16`) | 208 |
| decoy 32-bit tables | 64 |
| T slots in the blob | 272 × 256 entries (each 32-bit value + 32-bit mask) |
| real final-round byte tables | 16 |
| decoy byte tables | 16 |
| F slots in the blob | 32 × 256 entries (each 8-bit value + 8-bit mask) |
| lookups per 16-byte block | 224 (initial T round 16, 12 T rounds × 16, final 16) |
| generated C++ file | ≈1.35 MiB |
| Python table generation | ≈0.6 s on the build machine |

Hardening folded into the blob:

* **round encodings**: each table's output byte goes through a random *invertible*
  GF(2) 8×8 linear map (`_wb_rand_linear` rejects dependent rows); the next round
  un-does it, so the encoded values on the wire between rounds carry no AES state in
  the clear;
* **whitening**: round 1 indexes the real plaintext byte with `round_keys[0]` XORed
  into the table input, so the first round needs no separate AddRoundKey;
* **masks**: every stored entry is XOR-masked with its own 32-bit (T) / 8-bit (F)
  mask, and the emitted lookup XORs value and mask back together — a cached dump of
  the blob does not show a table network of recognizable AES words;
* **decoys and shuffling**: 64 unused 32-bit tables and 16 unused byte tables are
  mixed among the real ones, and the real tables are permuted through a random slot
  order array;
* **one load per lookup**: T entries are packed as one 64-bit pair (mask high, value
  low) and F entries as one 16-bit pair, so each lookup is a single load plus one XOR
  (`grit_wb_t_lookup` / `grit_wb_f_lookup`). The source comment records this as
  ~1.75× faster than separate value/mask arrays, and notes that the lookup tables are
  ~40 % of an encrypted pack read's time.

### The generated block function

`grit_wb_encrypt_block()` mirrors AES-256's structure exactly:

1. round 1: for each of 4 columns, XOR four T lookups indexed by the plaintext byte;
2. rounds 2…13: each column XORs four T lookups indexed by bytes of the previous
   round's encoded words (the `ShiftRows` column mapping lives in the slot indexing);
3. final round: 16 F lookups (`SubBytes` + `ShiftRows` + final `AddRoundKey`), no
   `MixColumns`.

No key material appears in the function: the function constants are only slot indices,
and the key exists solely in the masked tables' contents.

## 7. Runtime decode path

The runtime only ever needs AES **block encryption** (CFB decryption is
`P XOR E(prev_cipher_block)` and the GMAC tag mask is `E(K, nonce)`), which is why a
network that encrypts is enough and no inverse tables are needed. The V2 decoder is the
same code on native and web; the difference is only whether a large read fans out on
the worker pool (§ *Web* below).

### On-disk layout (V2)

An encrypted body is the header, then the chunk-tag table, then the CFB ciphertext:

| field | size | value |
|---|---:|---|
| magic (only when opened with the outer magic) | 4 | `GDE2` = `0x32454447` |
| format signature | 16 | `GDE2GMAC` followed by the 8 trailer bytes `00 00 00 00 00 00 00 01`, written where V1 kept the plaintext MD5 |
| plaintext length | 8 | `u64` |
| chunk count | 8 | `u64` |
| chunk geometry | 4 | `4096` (`ENCRYPTED_CHUNK_BLOCKS`, i.e. 64 KiB of ciphertext) |
| reserved | 4 | 0 |
| IV | 16 | per file |
| chunk tags | 16 × chunk count | one 128-bit GMAC tag per 64 KiB ciphertext chunk |
| ciphertext | `ceil(length/16) × 16` | AES-256-CFB, zero-padded to the block size |

One chunk is 64 KiB = 4096 AES blocks, so the tag table costs 16 bytes per 64 KiB
(**0.024 %** overhead); the last chunk of a file may be short and is
authenticated as-is. The reader refuses any file whose geometry does not match its
length (`chunk_blocks != 4096`, a chunk count inconsistent with the ciphertext length,
a ciphertext shorter than the header says), so a corrupt header cannot make it allocate
or read unbounded amounts. The V1/MD5 form is not accepted at all: `ERR_FILE_UNRECOGNIZED`
when the outer magic is present, `ERR_FILE_CORRUPT` when the signature is checked
directly.

### Per-chunk GMAC

Each tag authenticates the **ciphertext** of one chunk and is bound to that chunk's
position and to the file's shape:

```
H       = E(K, 0^16)                                  # GMAC hash key
nonce_i = IV XOR (i + 1)  (in the low 8 bytes)        # unique per file and chunk
tag_i   = GHASH_H(index || chunk_count || plaintext_length || C_i) XOR E(K, nonce_i)
```

Because the tag covers only ciphertext it is checked **before** decryption
(encrypt-then-MAC), and because it binds index, chunk count and plaintext length, a
flipped byte, a reordered/dropped/spliced chunk, a changed length or a truncated file
is detected. Each chunk has its own mask (the GCM nonce), so tags of different chunks
leak nothing about each other or about `H`.

`GHASH` is `core/crypto/ghash.h`: the GF(2^128) multiply in GCM bit order with two
implementations behind one API — a portable 8-bit table path and a hardware
carry-less-multiply path (PMULL on ARMv8 crypto, PCLMULQDQ on x86-64), chosen once per
process; wasm and cores without the crypto extension use the table path. The table is
64 KiB per hash key, built once and cached **thread-locally** (the hash key is
`E(K, 0)`, the same for every file of a pack, so a thread only compares the 16-byte key
after the first chunk). Measured 1.7 GiB/s on the build machine with the table path
versus 0.7 GiB/s for the earlier 4-bit form. In a white-box template `H` and the nonce
masks come from the compiled table network (§5); a key build computes them with
`CryptoCore::AESContext`.

### Open: header and tag table only

`open_and_parse_keystream()` (`core/io/file_access_encrypted.{h,cpp}`, patch 0005) is
the read entry point for both the pack directory and pack files:

```cpp
typedef bool (*BlockEncryptFunc)(const uint8_t in[16], uint8_t out[16]);
Error open_and_parse_keystream(Ref<FileAccess> p_base, BlockEncryptFunc p_block_encrypt,
                               bool p_with_magic = true, bool p_verify_at_open = false);
```

It reads the header, validates the signature and geometry, reads the tag table, and
keeps only the header values + tags for the lifetime of the open file; the base file
stays open for on-demand chunk reads. The pack key never exists: `key` is empty and the
CFB keystream and tag masks are asked from the provider one block at a time. It computes
`H = provider(0^16)` immediately; if the provider refuses a block (a debugger is
attached, or the tables are stale) the open fails with `ERR_FILE_CORRUPT` and a message
saying so.

With `p_verify_at_open = true` every chunk tag is checked during the open — the
encrypted **pack directory** uses this, because it is small and a template/pack mismatch
has to stop the pack from loading rather than surface as corrupt resources later. Pack
files are opened with `p_verify_at_open = false` and authenticate lazily.

The key path (`open_and_parse(p_base, key, MODE_READ)`) stays for editor/plain engine
builds and trusted dev tooling: it reads the buffered ciphertext, verifies **all** V2
tags first, then CFB-decrypts the whole body. The MD5 check is gone; the tag check
replaces it.

### Reading: on-demand chunks, one-chunk cache

A streaming reader hands out bytes only after the chunk that contains them has been
decoded and authenticated:

* a read that covers **part** of a chunk still decodes and authenticates the **whole**
  chunk before returning any of its bytes, so a seek pattern cannot dodge the check;
* CFB-128 needs only the previous *ciphertext* block, so the chunk is read from one AES
  block (16 bytes) in front of it (the first chunk starts from the IV). Random access
  therefore needs no replay from the file start;
* one decoded 64 KiB chunk is cached (`auth_plain` / `auth_plain_index`), so a reader
  that asks for 4 KiB at a time decodes and authenticates each chunk once, not sixteen
  times;
* a failed tag is sticky (`verify_failed`): every later read returns 0,
  `get_error()` reports `ERR_FILE_CORRUPT`, and nothing unauthenticated is returned.
  The cache and the keystream scratch are wiped with `SecureMemory::zero()` on close.

### Parallel decode: independent 64 KiB windows

A single read of **at least 1 MiB** (`STREAM_PARALLEL_MIN_BYTES`) is decoded as
independent CFB windows on Godot's `WorkerThreadPool`:

* a task handles **256 KiB of ciphertext = 4 chunks**; every task authenticates the
  chunks it decoded in the **same task**, so verification needs no second pass and no
  in-file-order digest;
* up to **8 tasks** by default (capped by the pool's thread count); the running game can
  cap it with `GRIT_DECODE_THREADS=1…8`, where **1 decodes on the calling thread**;
* a bounded **ciphertext slab pipeline** (one 256 KiB + 16-byte slot per in-flight
  task, at most 8) is reused as tasks complete, so memory stays bounded and no whole
  file is read before decoding;
* the head and tail of the read, and a file's short last chunk, go through the
  single-chunk path, which authenticates them too;
* submitted tasks are joined before `get_buffer()` returns — on the success and the
  failure paths — so a failed window fails the read (it returns 0,
  `ERR_FILE_CORRUPT`) instead of being reported as a successful short read.

The decode work is identical to the serial path (same table lookups, same keystream
order); only the concurrency changes.

### Web: identical code; threaded builds use the pool, `threads=no` decodes synchronously

The V2 loader and tag checks are compiled for wasm exactly as for native, so the
on-disk format and its verification are the same:

* **`threads=yes`** web templates: reads from the main thread (the pack directory
  verification at open, and any other main-thread read) use the worker pool exactly like
  native. A read that is already running inside a threaded `ResourceLoader` task is the
  case that cannot fan decode tasks out of the worker pool (a nested decode-task graph
  deadlocked the browser pthread pool), so those reads submit their 256 KiB windows to a
  **dedicated decode pool**: plain threads owned by the decoder (not `WorkerThreadPool`
  tasks), started once from the main thread when the encrypted pack is opened, that only
  ever run decode windows and never wait on another task. The bounded slab pipeline (one
  in-flight slab per worker, joined in submission order) is the same as the native path,
  and the format/authentication are identical. The pool uses
  `min(4, cores / 2)` workers by default; `GRIT_DECODE_THREADS` capping is still honoured
  where an environment can be set (a stocked browser export cannot), and if the threads
  cannot start the reader falls back to the serial path (the pre-2026-12-05 behaviour);
* **`threads=no`** web templates decode the same chunk windows **synchronously on the calling
  thread** with the same bounded slab memory and the same per-chunk authentication.
  `THREADS_ENABLED` is false there, so no thread is spawned; the parallel branch compiles out.
  Behaviour, format and authentication are identical; only the concurrency differs.

A `threads=yes` TPS demo export (encrypted V2) was measured with this path: the verbose log
reports "Grit: started 4 parallel encrypted-pack decode workers", Play→level loaded 2.94 s
(3.87 s before the dedicated pool) and no authentication or script errors. The published
site export's browser check is recorded in the README's current-state rows.

### Which builds stream

* **White-box templates (all Fast exports, native and web):** `§5`'s compiled-in table
  network is the block provider and `script_encryption_key_keystream_available()` is
  true, so the file is **fully streaming**: only header+tags are held, chunks are decoded
  on demand, and `E()` for both the CFB keystream and the GMAC tags comes from the same
  tables. The pack key never exists in the process.
* **Editor and plain engine builds** (explicit key, split-share key file): no keystream
  provider, so the loader copies the key and uses the buffered whole-file key path.
  These are trusted development tools; the same V2 format and tags are still verified,
  just before the buffered decryption.
* A template under a **debugger** (or a keyless split-share template) makes the loader
  take the zero-key fallback; that key is all zeros in a white-box template, so the
  fallback cannot accidentally work — it fails the tag check.

### Pack loader

Both load paths in `core/io/file_access_pack.cpp` were rerouted (patch 0005):

1. **Encrypted pack directory** (`PackedSourcePCK::try_open_pack`): when
   `PACK_DIR_ENCRYPTED` is set and the build has a keystream provider, the directory
   blob is opened with `open_and_parse_keystream(..., /*p_verify_at_open=*/true)`. The
   tags are checked **eagerly at load**, so a wrong or stale template fails the pack
   load immediately with a clear message instead of surfacing as corrupted files later.
2. **Encrypted entries** (the `FileAccessPack` constructor, entries flagged
   `PACK_FILE_ENCRYPTED`): `open_and_parse_keystream(..., /*p_verify_at_open=*/false)`;
   each chunk authenticates as it is read. On a failed open the underlying handle is
   unref'd before the error is raised, so the raw ciphertext cannot be read through a
   failed entry, and a failed entry **reads as nothing**.

`FileAccessPack` now reports a short read as a short read and propagates
`ERR_FILE_CORRUPT` from the layer below instead of pretending the requested length was
returned — a failed authentication can no longer look like a successful read of
zero/uninitialised bytes. In both paths the loader first calls
`script_encryption_key_keystream_available()`; if the build has no provider
(editor/split-share build, or a debugger is attached) it falls back to copying
`script_encryption_key_get()`'s 32 bytes into a `Vector` and using the buffered
`open_and_parse()`. The stack's `TOOLS_ENABLED` branch (explicit `p_decryption_key` when
the built-in key is zero) is unchanged from upstream, so editors can still open
encryptions they have the key for.

### Writer

`FileAccessEncrypted::_close()` in write mode emits V2: it zero-pads the buffered
plaintext to the AES block size, CFB-encrypts it, computes one GMAC tag per 64 KiB of
the resulting ciphertext (after encryption, because the tags cover ciphertext), then
writes magic/signature/length/chunk count/geometry/IV/tags/ciphertext. It wipes the
plaintext, the key (unlock + zero) and the hash key afterwards. The exporter's pack
writer still buffers one plaintext file at a time before writing it — that is the
trusted build machine, not the shipped runtime.

## 8. Key lifecycle and where secrets live

| artifact | path | contents | lifetime |
|---|---|---|---|
| user key | `project.godot` preset data → `.godot/export_credentials.cfg` (`script_encryption_key`, stock editor behaviour) | user key hex | persistent, editor-owned |
| user key (build input) | `<project>/.godot/grit/generated/script_encryption_key.txt`, `<...>/grit/vm/...` | user key hex | rewritten per export |
| pack key (build input) | `<project>/.godot/grit/generated/script_pack_key.txt`, `<...>/grit/vm/...` | per-export pack key hex | **left behind after the export**; rotate by exporting again |
| pack key (in flight) | `GRIT_PACK_KEY` env of the helper → SCons; `GODOT_SCRIPT_ENCRYPTION_KEY` in the editor process during packing | pack key hex | export duration; env restored in `_export_end()` |
| pack key (compiled) | `<engine>/out/grit-profiles/<hash>-.../core/script_encryption_key.gen.cpp`, compiled into the template | masked tables only | until the plugin deletes it before the next build |
| white-box seed | `GRIT_WB_SEED` env only | 16 random bytes | export duration |

The generated directory is `res://.godot/grit/generated` (project setting
`grit/export/generated_directory`); `.godot` is the editor's project-data folder and is
not part of the resource set the exporter scans, but the **plaintext pack key file does
live inside the project folder on the build machine** — treat that folder (or at least
`.godot/grit`) as build-secret material when archiving or sharing a project.

A crashed export can leave `GODOT_SCRIPT_ENCRYPTION_KEY` set to the pack key in that
editor process: restarting the editor is the safe recovery. The value is only ever
restored on the normal `_export_end()` path.

The isolated profile tree is keyed by the **user** key, not the pack key, so changing
the user key forces a full template rebuild; changing the per-export pack key only
regenerates `script_encryption_key.gen.cpp` and relinks. The plugin always goes through
the build ("a warm tree does that in a few seconds"), which is required because every
export has a fresh pack key.

## 9. Tests and verification

### Verification status

Verified 2026-12-03 on the build machine: a `tests=yes` editor build of this stack
(a scratch worktree), the unit suites below, fresh Fast templates for an HTML5 Fast
and a macOS Fast preset, and encrypted exports of a 256 MiB-asset project booted both
natively and in headless Chrome/WebGPU. Recorded results:

* **web parallel decode (2026-12-05, `2b2630811a0`):** the TPS demo HTML5 Fast export
  (`threads=yes`, encrypted V2, cold and warm Chrome 158/WebGPU profiles) loads with the
  dedicated decode pool ("Grit: started 4 parallel encrypted-pack decode workers"),
  0 authentication/script/GPU errors, Play→level 2.94 s warm (3.87 s with the previous
  loader-task serial decode); cold/warm full-run timings are in
  `out/editor-staging/Fast_Godot_4.8_BUILD.txt` / [`docs/WEB_SHADER_BAKING.md`](WEB_SHADER_BAKING.md).
* **unit suites:** 13 test cases / 492 assertions passed, 0 failed —
  `FileAccessEncrypted` 8 cases / 154 assertions (seven V2 cases plus the
  `GRIT_FAE_BENCH` case, whose body only runs when that env var is set), `GHASH`
  4 / 330, `EditorExportPreset` 1 / 8; the negative-path ERROR lines are expected;
* **bench** (plain-AES stand-in provider, 256 MiB payload): open `0.000 s` (the O(1)
  header parse only); one full read 0.263-0.286 s at the default 8 decode tasks
  (≈893-975 MiB/s) versus 1.363-1.382 s at `GRIT_DECODE_THREADS=1` (≈185-188 MiB/s);
  512 MiB at 8 tasks 0.744-0.753 s (≈680-688 MiB/s); on-disk 268,501,052 B for a
  268,435,456 B payload (header + 64 KiB-chunk tags = 0.024 % overhead, plus padding
  of a non-block-aligned last chunk);
* **native export** (macOS Fast, encrypted directory and files): pck 268,581,404 B,
  9 `GDE2GMAC` bodies, 0 `res://` strings, pack key 0 occurrences in both the template
  binary and the pck; boot:
  `BIG-PART open_us=140 read64k_us=537`, `BIG-FULL open_us=23 read_us=373706`
  (268,435,456 B ≈685 MiB/s through the native worker pool), and a seeked
  4,194,309 B read in 7,315 us;
* **web export** (HTML5 Fast, `threads=no`, same project and preset): pck
  268,581,404 B, `index.wasm` 50,614,585 B, same pack/key checks pass; headless
  Chrome/WebGPU boot prints `WebGPU 1.0 - Forward+` and
  `BIG-PART open_us=65 read64k_us=615`, `BIG-FULL open_us=20 read_us=2301435`
  (268,435,456 B ≈111 MiB/s, synchronous chunk windows because the template has no
  threads), seeked 4,194,309 B read 35,560 us; no pack, authentication or script
  errors (only the usual unbaked-WGSL compile warnings). That run predates the loader-task
  serial-decode fix above; the published TPS export now uses `threads=yes` + encrypted V2 and
  boots with the same 0-error check (README current-state rows).

The numbers above come from a build of the same tree the stack commit with this
document reproduces (round-trip re-verified 2026-12-03); timings vary with machine
load, and the build identity is recorded in the README's *Current state* rows.

The last recorded end-to-end check is the earlier white-box port: `d0bcf08cea3`
re-ported the 4.7.2 scheme to 4.8 on 2026-11-26 and records an encrypted `test_project`
export with no plaintext resource paths, booting in Chrome/WebGPU with **0 errors and
no key present**, and an unencrypted export byte-identical to before. That run predates
the V2 format, so it does not verify this port.

### Unit suites (`tests=yes`)

`tests/core/io/test_file_access_encrypted.cpp` (patch layer 0007) drives the shipping
V2 API with a stand-in AES-256 block provider and checks:

* the writer emits the V2 header — magic, `GDE2GMAC` signature, plaintext length,
  chunk count and chunk geometry;
* keystream decoding matches the key path byte for byte (a 1000-byte payload that is
  not a multiple of the AES block size, with and without the outer `GDEC` magic),
  including seeked and whole-file reads and an empty payload;
* a partial read inside a damaged chunk still fails (the whole chunk is decoded and
  authenticated first), while an untouched chunk of the same file still reads — the
  tags are independent per chunk — and restoring the byte makes the file verify again;
* tag tampering, tag reordering, a changed plaintext length, a chunk count that does
  not match the length, and a truncated payload are all refused; the eager form
  (`p_verify_at_open`) fails at open;
* the no-magic form authenticates with the same tags;
* an MD5-era (V1) file is refused — `ERR_FILE_UNRECOGNIZED` with the outer magic,
  `ERR_FILE_CORRUPT` when the signature is checked directly;
* a 3 MiB + 7 read (above the 1 MiB threshold) exercises the parallel windows: an
  aligned whole-file read, a read starting and ending inside chunks, odd-size
  sequential reads, a wrong provider key, and a damaged chunk in the middle of the
  read.

`tests/core/crypto/test_ghash.cpp` has the known answers: an independent bitwise GCM
multiply, the NIST GCM test vectors, and that the hardware and portable table paths
agree. `tests/editor/test_editor_export_preset_key.cpp` keeps covering the
repeated-export fix.

Benchmark the reader path with:

```sh
GRIT_FAE_BENCH=1 GRIT_FAE_BENCH_MB=256 <tests-enabled engine> --test --test-case="*FileAccessEncrypted*"
```

(The bench's provider is plain AES, not the table network, so it measures the
`FileAccessEncrypted` plumbing; run it with `GRIT_DECODE_THREADS=1` and `=8` to see the
serial and parallel window paths. Measured 2026-12-03: 0.263-0.286 s for 256 MiB at 8
tasks (≈893-975 MiB/s) vs 1.363-1.382 s at `GRIT_DECODE_THREADS=1` (≈185-188 MiB/s).
The generated network alone was recorded at ~168 MiB/s of block encryption per thread
for the earlier white-box port — an indicative figure for the *white-box* block rate,
not a PCK throughput promise; the exports above are faster because they decode chunks
concurrently.)

The `resolve_script_encryption_key()` repeated-export regression test passes in the
same 13-case run; the earlier V1-era result (reverting the change makes it fail with
the second key resolving to the first) is unchanged by the V2 port.

### Table-network check

`core_builders.encryption_key_builder` can be driven outside SCons (stub the `methods`
module), the emitted `script_encryption_key.gen.cpp` for a known key/seed compiled with
`clang++ -std=c++17`, and the provider called directly. Against the FIPS-197 C.3
AES-256 ECB vector (key `000102…1f`, plaintext `00112233…eeff`) the generated provider
returns `8ea2b7ca516745bfeafc49904b496089`; `script_encryption_key_keystream_available()`
is true; `script_encryption_key_get()` writes 32 zero bytes; two seeds produce
different blobs that both emit the same vector. The V2 port consumes the same block
function for the keystream **and** the GMAC tags, and the table generator is unchanged.
The two encrypted end-to-end exports above decode and authenticate 256 MiB through
those generated tables, so the table network is exercised end to end; the standalone
FIPS known-answer check was not re-run in this pass.

### Export-level recipe

```sh
# Headless encrypted export (the preset's Encryption section must have a 64-hex key)
~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot --headless \
  --path /path/to/project --export-release "HTML5 Fast" /tmp/enc/index.html

# 1. the pack uses the V2 authenticated format (the signature is inside each body)
python3 - <<'PY'
d = open('/tmp/enc/index.pck', 'rb').read()
print(d.count(b'GDE2GMAC'))                                    # expect > 0
PY
# 2. no plaintext resource paths in the pack (encrypt_directory on)
strings -a /tmp/enc/index.pck | grep -c 'res://'                 # expect 0
# 3. the pack key is never stored in the shipped files, as text or as raw bytes
python3 - <<'PY'
key = bytes.fromhex(open('/path/to/project/.godot/grit/generated/script_pack_key.txt').read().strip())
for name in ('/tmp/enc/index.wasm', '/tmp/enc/index.pck'):
    print(name, open(name, 'rb').read().count(key))             # expect 0 0
PY
# 4. boot as usual: serve with COOP/COEP and drive headless Chrome; expect
#    "Godot Engine v4.8.rc.custom_build [<stack hash>]" and 0 script/validation errors
# 5. in the export dialog, export the same preset a second time without closing the
#    editor: the second pack must boot too (each export gets its own pack key)
# 6. the same encrypted export as a native Fast preset (macOS Fast): the exported app
#    must boot with its V2 pack, through the native template/loader (a read of a large
#    encrypted asset uses the native worker-pool path)
# 7. tamper check: flip one byte in a copy of the pack inside an encrypted file's
#    payload (a location the directory check does not cover); reading that file must
#    fail with ERR_FILE_CORRUPT, not return garbage, while unrelated files still read
```

Steps 1-4 and 6 were run 2026-12-03 for both presets on a V2 pack (9 `GDE2GMAC`
bodies, 0 `res://`, 0 key occurrences, clean boots with the timing lines quoted above).
Step 5 was not re-run at export level in this pass: it is covered by the
`EditorExportPreset` unit regression test and should be repeated in the export dialog
when validating a release. Step 7 (tamper at the export level) was not re-run either:
the unit suites cover per-chunk tampering, reordering, length/geometry changes and
truncation. The unencrypted-export byte-identity comparison was not repeated either; it
remains the cheapest regression check whenever the plain path is touched.

## 10. Limits of the obfuscation

* **Hardened obfuscation, not DRM.** The tables defeat automated key recovery and make
  a breakpoint yield one 16-byte keystream block instead of a key, but a determined
  analyst can disassemble the tables, emulate the network, or dump decrypted assets
  from a running game. The user-key/table-layout split does not change that.
* **Web is the weakest target**: no debugger hook, and the wasm/JS environment makes
  instrumentation easier. Native builds get the platform hooks, but a root-level
  debugger can still disable them.
* **Integrity is a keyed per-chunk GMAC.** A 128-bit tag over every 64 KiB ciphertext
  chunk, bound to the chunk index, the chunk count and the plaintext length, and
  verified **before** decryption. It detects corruption, wrong-template/wrong-key
  mismatches, and any tampering, reordering, dropping, splicing or truncation of
  chunks. It replaces the old unkeyed MD5 (and there is no whole-file integrity hash
  inside the container any more). It is not a signature: the template+pack pair is not
  bound to a user or machine, so anyone holding both can still run the game and dump
  the assets it reads; forging a chunk would require reproducing GCM authentication
  under the pack key, not just recomputing a checksum.
* **Plaintext is per chunk, not whole-file.** A streaming template holds the header and
  the tag table (16 bytes per 64 KiB), the currently decoded chunk(s), the caller's read
  buffer, and — for a large read — the bounded ciphertext slab (at most eight
  256 KiB + 16-byte slots by default). A memory dump of a running game exposes the
  resources it has read, not the key; the cached chunk and keystream scratch are wiped
  on close. Editor/plain engine builds with an explicit key still buffer the whole file
  (trusted dev tools), and the exporter buffers one plaintext file while packing (the
  trusted build machine).
* **The pack key is visible during the build** (env vars, `script_pack_key.txt`,
  the generated source in the profile tree before/after compilation). Protect the
  build machine, not only the shipped artifacts.
* **Templates are single-use, and the format is a break.** A template only decodes the
  pack it was built for; an old template paired with a new pack (or vice versa) fails
  at pack load on the directory's GMAC check, with the "template does not match the
  pack" message instead of surfacing corrupt files. The V2 format also refuses V1/MD5
  packs outright, so even a matching pre-port pair cannot be reused: re-export rather
  than reusing artifacts.

## 11. Files

| file | layer | role |
|---|---|---|
| `core/core_builders.py` | `0005` | table-network generator, split-share form, anti-debug prelude, `encryption_key_builder` |
| `core/SCsub` | `0005` | `CommandNoCache` key source (`env.Value` for user key, seed, pack key) |
| `core/crypto/ghash.{h,cpp}` | `0005` | GHASH/GMAC GF(2^128) multiply: 8-bit table path + PMULL/PCLMULQDQ hardware path, per-key 64 KiB table, `GHASHState` accumulator |
| `core/io/file_access_encrypted.{h,cpp}` | `0005` | V2 header/tag writer, `BlockEncryptFunc`, `open_and_parse_keystream()` (eager/lazy), on-demand chunk decode + one-chunk cache, parallel 64 KiB windows (WorkerThreadPool, plus the web loader-task dedicated decode pool), GMAC verification, wiping |
| `core/io/file_access_pack.{h,cpp}` | `0005` | eager authentication of the encrypted pack directory, lazy per-chunk authentication of entries, keystream/key fallback, short-read and `ERR_FILE_CORRUPT` propagation, unreadable-on-failure |
| `core/object/script_language.h` | `0005` | declarations of the three generated symbols |
| `modules/grit/editor/grit_export_plugin.{h,cpp}` | `0001` | export wiring: pack-key generation, env injection/restore, key files, stale-key invalidation, helper gates, filter defaulting |
| `editor/export/editor_export_preset.cpp` | `0005` | key resolution: an environment override is re-read on every call (repeated exports), the preset key is cached |
| `tools/grit_build.py` | `0007` | key-file parsing/validation, keystream marker, profile-tree keying, child env (`SCRIPT_AES256_ENCRYPTION_KEY`, `GRIT_PACK_KEY`, `GRIT_WB_SEED`) |
| `tests/core/io/test_file_access_encrypted.cpp` | `0007` | V2 format/signature, keystream-vs-key, empty payload, partial-read authentication, tag tamper/reorder/length/geometry/truncation, no-magic, V1 rejection, >= 1 MiB parallel-window tests |
| `tests/core/crypto/test_ghash.cpp` | `0007` | GHASH known answers: independent bitwise multiply, NIST GCM vectors, hardware vs table paths, reset/independent states |
| `tests/core/io/test_fae_bench.cpp` | `0007` | reader benchmark over serial and parallel window paths (`GRIT_FAE_BENCH`, `GRIT_FAE_BENCH_MB`) |
| `tests/editor/test_editor_export_preset_key.cpp` | `0007` | repeated-export regression test (environment override is not cached) |
| git history: `d0bcf08cea3`, and `docs/WEBGPU_HANDOFF.md` before `a60b4830a31` | history | the 4.8 white-box port's original write-up and verification; the 4.7.2 V2 files are the reference for the streaming re-port |

The status line at the top of this document and the README's *Current state* table are
the only places that should carry dates/versions; if the implementation changes, update
both rather than appending history here. The numbers in
[Tests and verification](#9-tests-and-verification) came from a real run on
2026-12-03 — never replace them with estimates; re-measure after a change instead.

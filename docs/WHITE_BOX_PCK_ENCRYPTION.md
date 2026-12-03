# White-box PCK encryption (Fast exports)

Status: **2026-12-03 — implemented in the `4.8-rc1` patch stack** (the README's
*Current state* row names the build identity of the artifacts this source produces).
The PCK encryption *format* is stock Godot (AES-256-CFB file bodies + MD5 header);
what this stack adds is that the **per-export pack key is baked into a white-box
AES-256 table network** compiled into the project's Fast template, so the exported
game never holds the pack key. Ported to 4.8 on 2026-11-26 (git history:
`d0bcf08cea3`, provenance in `git show d0bcf08cea3:WEBGPU_HANDOFF.md`, section *PCK
encryption — white-box keystream*). The generated table network has been re-validated
against the FIPS-197 AES-256 ECB vector, and the in-tree tests plus the
repeated-export fix are covered in [Tests and verification](#9-tests-and-verification).

This document is engine reference material for the implementation as it exists in
the patch stack. The stack's current-state summary and build/export rules stay in the
top-level [README](../README.md).

## 1. What it is for, and what it does not do

HTML5 exports ship their resources as a `.pck` next to `godot.wasm`. Stock Godot
encrypts a PCK with a 256-bit key compiled into the export template, which normally
means one template build per key. The Fast export pipeline already builds a template
per project (Grit compiles the project's GDScript into it), so this stack uses a
**fresh random pack key for every export** and bakes that key into white-box lookup
tables inside that one template. The pack is encrypted with the same key.

| threat | effect |
|---|---|
| static extraction from the shipped wasm/binary | no pack key exists as bytes or instruction immediates; only a masked, shuffled table network |
| process memory dump / breakpoint at the decode loop | the process holds the tables and, transiently, one 16-byte CFB keystream block; `script_encryption_key_get()` returns zeros in a white-box template |
| copying the PCK to another template / another export | fails — the tables are keyed to that export's pack key |
| `strings`/`grep` over the pack | resource paths and scripts are not plaintext (`Encrypt Index` also encrypts the directory) |

Not protected (by design; see [Limits](#10-limits-of-the-obfuscation)):

* a determined analyst can reverse or emulate the table network — this is hardened
  obfuscation, not DRM;
* decrypted resources live in process memory while open, exactly as in stock Godot
  (the format is not a streaming/authenticated container);
* the per-file integrity check is the stock unkeyed MD5 — it catches corruption and
  template/pack mismatches, not a targeted attacker with known plaintext;
* the build machine sees the plaintext pack key during the export (`§8`);
* web builds have no debugger-detection hook, so anti-debug does nothing there.

## 2. The two keys

| key | source | role | present at runtime? |
|---|---|---|---|
| **user / script encryption key** (32 bytes, 64 hex) | preset *Encryption → Encryption Key*, or the `GODOT_SCRIPT_ENCRYPTION_KEY` environment variable (env wins) | seeds the table *encoding* and identifies the isolated build tree; **not** the key the pack is encrypted with | no — it is not compiled into a white-box template at all |
| **pack key** (32 random bytes) | generated per export by `CryptoCore::generate_random()` (OS CSPRNG) | encrypts the PCK; the same key is baked into the template's tables | no — only table-encoded |
| **white-box seed** (16 random bytes) | `GRIT_WB_SEED`, `secrets.token_hex(16)` per export | randomises table encodings/slot order so every export differs | n/a (not secret; affects table bytes only) |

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
   then writes the PCK: files matching the include/exclude filters are encrypted
   individually, and the directory is encrypted if *Encrypt Index* is on; both use the
   pack key through the injected env var.
10. **Cleanup.** `GritExportPlugin::_export_end()` restores
    `GODOT_SCRIPT_ENCRYPTION_KEY` to its previous value (or unsets it) so the pack key
    cannot leak into the next export.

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
**Windows Fast** preset. The 4.8 port and its verification were done on HTML5 Fast (the
case the README calls out), and the generated anti-debug prelude has hooks for macOS,
Windows and Linux, which is what a native Fast template needs. Stock (non-Fast)
platforms are untouched: they keep upstream Godot's compiled-in-key scheme.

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
When tracing is detected the provider reports unavailable; the pack loader then takes
the zero-key fallback and the MD5 check fails, so **an encrypted pack does not open
under a debugger** — the intended outcome, not a bug.

### Why the file is rebuilt for every export

The per-export pack key and seed are SCons command values (`env.Value`), and the
target is `CommandNoCache`, so each export regenerates the file; the helper also
deletes any earlier generated key file in the profile trees before building, for
toolchains whose script predates the `env.Value` dependencies. Without this, a warm
tree would keep the previous export's tables, the pack would be encrypted with the new
key, and the template would fail with the MD5/template-mismatch error.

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
`P XOR E(prev_cipher_block)`), which is why a network that encrypts is enough and no
inverse tables are needed.

### `FileAccessEncrypted::open_and_parse_keystream()`

Added next to the stock `open_and_parse()` (`core/io/file_access_encrypted.{h,cpp}`,
patch 0005), with a function-pointer provider type:

```cpp
typedef bool (*BlockEncryptFunc)(const uint8_t in[16], uint8_t out[16]);
Error open_and_parse_keystream(Ref<FileAccess> p_base, BlockEncryptFunc p_block_encrypt,
                               bool p_with_magic = true);
```

It reads exactly the stock file header — optional `GDEC` magic, 16-byte MD5, `u64`
plaintext length, 16-byte IV — reads the whole ciphertext body, then decodes
CFB-128 block by block: `keystream = provider(prev)`, XOR into the data, `prev` =
ciphertext block, starting from the IV. The `key` vector is cleared ("no key exists in
this process"), and the keystream/`prev`/cipher temporaries are wiped with
`SecureMemory::zero()` on both success and failure. The stock MD5 check runs on the
plaintext afterwards; if the provider returns false mid-block the open fails with
`ERR_UNAVAILABLE` ("The white-box keystream provider refused a block (a debugger may
be attached).") and the plaintext buffer is cleared.

### Pack loader

Both stock load paths in `core/io/file_access_pack.cpp` were rerouted (patch 0005):

1. **Encrypted pack directory** (`PackedSourcePCK::try_open_pack`): when
   `PACK_DIR_ENCRYPTED` is set and the build has a keystream provider, the directory
   blob is opened with `open_and_parse_keystream(..., false)`. It is verified at pack
   open, so a mismatched template fails the pack load instead of surfacing as
   corrupted files later.
2. **Encrypted files** (the `FileAccessPack` constructor, entries flagged
   `PACK_FILE_ENCRYPTED`): the same call for each file as it is opened, and on failure
   the underlying handle is unref'd before the error is raised, so the raw ciphertext
   cannot be read through a failed entry.

In both paths the loader first calls `script_encryption_key_keystream_available()`;
if the build has no provider (editor/split-share build, or a debugger is attached) it
falls back to copying `script_encryption_key_get()`'s 32 bytes into a `Vector` and
using the stock `open_and_parse()`. In a white-box template that key is all zeros, so
the fallback cannot accidentally work — it fails the MD5 check, which is the desired
"no pack under a debugger / no table-key recovery" behaviour. The stack's
`TOOLS_ENABLED` branch (explicit `p_decryption_key` when the built-in key is zero) is
unchanged from upstream, so editors can still open encryptions they have the key for.

There is one full decryption per opened file: the stock `FileAccessEncrypted` design
reads and decodes the whole file when it is opened (no streaming, no random-access CFB
windows). The white-box port deliberately kept that semantics so the on-disk format
and the rest of the engine did not change.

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

### Recorded port verification (2026-11-26, git history)

`d0bcf08cea3` re-ported the 4.7.2 white-box scheme to 4.8 and records: an encrypted
`test_project` export contains no plaintext resource paths, boots in Chrome/WebGPU with
**0 errors and no key present**, and an unencrypted export is byte-identical to before
the port. That is the last recorded end-to-end check; re-run the recipe below after
changing any of the encryption code.

### Table-network check (re-done for this document)

`core_builders.encryption_key_builder` can be driven outside SCons (stub the `methods`
module), the emitted `script_encryption_key.gen.cpp` for a known key/seed compiled
with `clang++ -std=c++17`, and the provider called directly. Against the FIPS-197 C.3
AES-256 ECB vector (key `000102…1f`, plaintext `00112233…eeff`) the generated provider
returns `8ea2b7ca516745bfeafc49904b496089` — the tables implement AES-256 block
encryption, as the CFB decoder requires. The same run showed
`script_encryption_key_keystream_available() == true` and
`script_encryption_key_get()` writing 32 zero bytes. With two different seeds the
blobs differ, while the Python-emulated block function emits the same FIPS vector both
times.

### Export-level recipe

```sh
# Headless encrypted export (the preset's Encryption section must have a 64-hex key)
~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot --headless \
  --path /path/to/project --export-release "HTML5 Fast" /tmp/enc/index.html

# 1. no plaintext resource paths in the pack (encrypt_directory on)
strings -a /tmp/enc/index.pck | grep -c 'res://'                 # expect 0
# 2. the pack key is never stored in the shipped files, as text or as raw bytes
python3 - <<'PY'
key = bytes.fromhex(open('/path/to/project/.godot/grit/generated/script_pack_key.txt').read().strip())
for name in ('/tmp/enc/index.wasm', '/tmp/enc/index.pck'):
    print(name, open(name, 'rb').read().count(key))             # expect 0 0
PY
# 3. boot as usual: serve with COOP/COEP and drive headless Chrome; expect
#    "Godot Engine v4.8.rc.custom_build [<stack hash>]" and 0 script/validation errors
# 4. in the export dialog, export the same preset a second time without closing the
#    editor: the second pack must boot too (each export gets its own pack key)
```

Comparing with a plaintext export of the same project: the unencrypted PCK is
byte-identical to a pre-change build, which is the cheapest regression check that the
encryption path did not disturb the plain path.

### In-tree tests

The unit fixture was ported to the shipping format (patch layer 0007). It drives
`open_and_parse_keystream()` with a stand-in AES-256 provider and checks:

* keystream decoding against the stock key path for payload sizes from 1 to 999 bytes,
  with and without the `GDEC` magic;
* an empty payload, and that the provider is called exactly once per 16-byte ciphertext
  block with the file's IV as its first input (the CFB contract);
* a wrong provider key fails the MD5 check, a refused block aborts the open with
  `ERR_UNAVAILABLE`, and flipped ciphertext/MD5 bytes or a truncated file are rejected;
* seeked and whole-file reads return the plaintext.

`tests/editor/test_editor_export_preset_key.cpp` covers the repeated-export fix:
after the exporter repoints `GODOT_SCRIPT_ENCRYPTION_KEY` at a second key, the preset
resolves the second key (a cached first resolution would encrypt the new pack with a
key its template does not carry). `tests/core/io/test_fae_bench.cpp` and
`tests/core/crypto/test_ghash.cpp` were moved to the current `CryptoCore::AESContext`
API as well, so `tests=yes` builds compile again. Benchmark the reader path with:

```sh
GRIT_FAE_BENCH=1 GRIT_FAE_BENCH_MB=256 <tests-enabled engine> --test --test-case="*FileAccessEncrypted*"
```

(The bench's provider is plain AES, not the table network, so it measures the
`FileAccessEncrypted` plumbing; the generated network alone ran at ~168 MiB/s of block
encryption per thread on the build machine — an indicative figure, not a PTY/PCK
throughput promise.)

**Verified 2026-12-03:** a `tests=yes` editor build compiles the whole tree (the
previous stale fixture / old AES calls were the only blockers), the
`FileAccessEncrypted`, `GHASH` and `EditorExportPreset` suites pass (15 cases, 479
assertions), and reverting the `resolve_script_encryption_key()` change makes the new
`EditorExportPreset` regression test fail with the second key resolving to the first —
i.e. the test reproduces the repeated-export bug, not just the fix.

## 10. Limits of the obfuscation

* **Hardened obfuscation, not DRM.** The tables defeat automated key recovery and make
  a breakpoint yield one 16-byte keystream block instead of a key, but a determined
  analyst can disassemble the tables, emulate the network, or dump decrypted assets
  from a running game. The user-key/table-layout split does not change that.
* **Web is the weakest target**: no debugger hook, and the wasm/JS environment makes
  instrumentation easier. Native builds get the platform hooks, but a root-level
  debugger can still disable them.
* **Integrity is stock MD5.** It detects corruption and wrong-template/wrong-key
  mismatches; it is not a MAC. Anyone able to rewrite ciphertext and recompute MD5 for
  a known plaintext can tamper with that file.
* **Plaintext in memory.** Each opened encrypted file is fully decrypted in the
  process (stock semantics); a memory dump of a running game exposes the resources,
  not the key.
* **The pack key is visible during the build** (env vars, `script_pack_key.txt`,
  the generated source in the profile tree before/after compilation). Protect the
  build machine, not only the shipped artifacts.
* **Templates are single-use.** A template only decodes the pack it was built for; an
  old template paired with a new pack (or vice versa) fails at pack load with the MD5
  mismatch message. Re-export rather than reusing artifacts.

## 11. Files

| file | layer | role |
|---|---|---|
| `core/core_builders.py` | `0005` | table-network generator, split-share form, anti-debug prelude, `encryption_key_builder` |
| `core/SCsub` | `0005` | `CommandNoCache` key source (`env.Value` for user key, seed, pack key) |
| `core/io/file_access_encrypted.{h,cpp}` | `0005` | `BlockEncryptFunc`, `open_and_parse_keystream()`, CFB decode, MD5 check, buffer wiping |
| `core/io/file_access_pack.cpp` | `0005` | keystream provider on the encrypted-directory and encrypted-file load paths, fallback, unreadable-on-failure |
| `core/object/script_language.h` | `0005` | declarations of the three generated symbols |
| `modules/grit/editor/grit_export_plugin.{h,cpp}` | `0001` | export wiring: pack-key generation, env injection/restore, key files, stale-key invalidation, helper gates, filter defaulting |
| `editor/export/editor_export_preset.cpp` | `0005` | key resolution: an environment override is re-read on every call (repeated exports), the preset key is cached |
| `tools/grit_build.py` | `0007` | key-file parsing/validation, keystream marker, profile-tree keying, child env (`SCRIPT_AES256_ENCRYPTION_KEY`, `GRIT_PACK_KEY`, `GRIT_WB_SEED`) |
| `tests/core/io/test_file_access_encrypted.cpp` | `0007` | keystream decode/format/MD5/tamper/seek tests for the shipping API |
| `tests/core/io/test_fae_bench.cpp`, `tests/core/crypto/test_ghash.cpp` | `0007` | reader benchmark and GHASH vectors on the current `CryptoCore::AESContext` API |
| `tests/editor/test_editor_export_preset_key.cpp` | `0007` | repeated-export regression test (environment override is not cached) |
| git history: `d0bcf08cea3`, and `docs/WEBGPU_HANDOFF.md` before `a60b4830a31` | history | the 4.8 port's original write-up and verification |

The status line at the top of this document and the README's *Current state* table are
the only places that should carry dates/versions; if the implementation changes, update
both rather than appending history here.

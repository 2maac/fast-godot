# GDScript API added by the Fast Godot stack

This document lists every **GDScript-visible API addition** of the Fast Godot editor relative to the
upstream Godot commit it is based on (upstream master `7c97c29779`, the 4.8-rc state). That is: new
methods, properties, enum constants and classes that a GDScript can call but a vanilla Godot 4.8-rc1
build does not have.

It covers the two patch layers with a GDScript surface:

| layer | what it adds |
|---|---|
| `0005-engine-renderer-patches` | the MABA 3 temporal upscaler mode and the dynamic-resolution governor: `Viewport` / `RenderingServer` methods, properties and enum constants |
| `0002-modules-cffi` | the **CFFI** native-FFI module: 14 classes (one engine singleton) with 77 explicit methods and 17 properties |

Everything else in the stack (Grit AOT compiler `0001`, the web/HTML5 Fast platform `0003`, the
WebGPU driver `0004`, third-party sources `0006`, tools/fixtures/docs `0007`, the `0099` misc layer)
adds **no** GDScript classes or methods — see [§3](#3-layers-with-no-gdscript-api).

**Verified against:** `~/Applications/Fast_Godot_4.8.app` — `4.8.rc.custom_build.7c97c2977` —
by dumping `ClassDB` from the shipping editor and by diffing every `ClassDB` registration site in the
stack against the pinned upstream commit (commands in [§5](#5-how-this-list-was-produced)). The
ClassDB dump is the source of the signatures below; the counts are exact for this build.

**Totals:** 111 GDScript methods (13 engine + 98 CFFI, of which 21 are property accessors), 21
properties, 2 new enum constants, 14 new classes.

---

## 1. Engine: dynamic resolution + MABA 3 (patch `0005`)

The MABA 3 temporal upscaler (scaling mode 6) and the dynamic-resolution ("Auto") governor are both
stack additions. The upscaler itself is selected through the built-in `Viewport.scaling_3d_mode`
property; the new API below is the governor's control and readback surface. Behaviour (current code):

- The governor runs only when `scaling_3d_mode == Viewport.SCALING_3D_MODE_MABA`; off by default.
- **Ladder:** the upstream MABA ladder, 1 % rungs from **0.35 (rung −15)** to **1.00 (rung 51,
  native)**; `min_scale` defaults to 0.35 (whole ladder) and `max_scale` to 1.0.
- **Start:** Dynamic starts at the upstream **Balanced rung (10 = 0.59)**, clamped into
  `[dynamic_resolution_min_scale, dynamic_resolution_max_scale]` (`MabaSetMode()`).
- **Target:** by default (`dynamic_resolution_target_fps` `0`, and `1`) the budget is the display's
  **VSync interval** — queried from the display server and re-queried periodically (the web display
  server reports the rAF cadence measured at startup; 60 FPS fallback when the platform cannot
  report a refresh rate). A value `> 1` is an explicit FPS budget (`MabaSetTargetFps()`). Changing
  the target or the range keeps the rung and resets the controller counters.
- **Timing input** is GPU-only frame time (`MabaBeginFrameGpu`): native timestamp queries, or on
  WebGPU the driver's queue-submit → completion wall clock; a platform with neither uses the
  presented interval.
- **Down:** EMA-smoothed frame time over the target for 20 consecutive frames → −1 rung. **Up:**
  after the budget has been held, a probe climbs at least 1 rung and as many as the measured
  headroom predicts (≤ 16 rungs, fitted to 90 % of the budget); a failed probe reverts to the probe's
  start rung and doubles the wait (up to 3600 good frames), 300 good frames prove a step and halve
  the wait back.
- While enabled the user's `Viewport.scaling_3d_scale` preset is ignored and restored on disable;
  the current rung's scale is read back with `get_dynamic_resolution_scale()`.

### 1.1 `Viewport` methods (9)

| Method | Signature |
|---|---|
| `get_dynamic_resolution_scale` | `get_dynamic_resolution_scale() -> float` — the effective internal 3D scale in use (the adapted value when the governor is active; otherwise `scaling_3d_scale`) |
| `set_dynamic_resolution_enabled` / `is_dynamic_resolution_enabled` | `set_dynamic_resolution_enabled(enabled: bool)` / `is_dynamic_resolution_enabled() -> bool` |
| `set_dynamic_resolution_target_fps` / `get_dynamic_resolution_target_fps` | `set_dynamic_resolution_target_fps(target_fps: int)` / `get_dynamic_resolution_target_fps() -> int` |
| `set_dynamic_resolution_min_scale` / `get_dynamic_resolution_min_scale` | `set_dynamic_resolution_min_scale(min_scale: float)` / `get_dynamic_resolution_min_scale() -> float` |
| `set_dynamic_resolution_max_scale` / `get_dynamic_resolution_max_scale` | `set_dynamic_resolution_max_scale(max_scale: float)` / `get_dynamic_resolution_max_scale() -> float` |

### 1.2 `Viewport` properties (4)

| Property | Type | Default | Getter | Setter | Project setting |
|---|---|---|---|---|---|
| `dynamic_resolution_enabled` | `bool` | `false` | `is_dynamic_resolution_enabled` | `set_dynamic_resolution_enabled` | `rendering/scaling_3d/dynamic_resolution/enabled` |
| `dynamic_resolution_target_fps` | `int` | `0` (`0`/`1` = VSync; `> 1` = explicit FPS) | `get_dynamic_resolution_target_fps` | `set_dynamic_resolution_target_fps` | `rendering/scaling_3d/dynamic_resolution/target_fps` |
| `dynamic_resolution_min_scale` | `float` | `0.35` | `get_dynamic_resolution_min_scale` | `set_dynamic_resolution_min_scale` | `rendering/scaling_3d/dynamic_resolution/min_scale` |
| `dynamic_resolution_max_scale` | `float` | `1.0` | `get_dynamic_resolution_max_scale` | `set_dynamic_resolution_max_scale` | `rendering/scaling_3d/dynamic_resolution/max_scale` |

The property accessor methods above are themselves added ClassDB methods (they are what makes the
properties scriptable); the four project settings are the defaults for a project's root viewport.

### 1.3 `RenderingServer` methods (4)

| Method | Signature |
|---|---|
| `viewport_set_dynamic_resolution_enabled` | `viewport_set_dynamic_resolution_enabled(viewport: RID, enabled: bool)` |
| `viewport_set_dynamic_resolution_target_fps` | `viewport_set_dynamic_resolution_target_fps(viewport: RID, target_fps: int)` |
| `viewport_set_dynamic_resolution_scale_range` | `viewport_set_dynamic_resolution_scale_range(viewport: RID, min_scale: float, max_scale: float)` |
| `viewport_get_dynamic_resolution_scale` | `viewport_get_dynamic_resolution_scale(viewport: RID) -> float` |

### 1.4 Enum constants

| Constant | Value | Status |
|---|---|---|
| `Viewport.SCALING_3D_MODE_MABA` | `6` | **new** (appended after `SCALING_3D_MODE_NEAREST`, so old saved values keep their meaning) |
| `RenderingServer.VIEWPORT_SCALING_3D_MODE_MABA` | `6` | **new** |
| `Viewport.SCALING_3D_MODE_MAX` | `7` | **changed** (was `6`) |
| `RenderingServer.VIEWPORT_SCALING_3D_MODE_MAX` | `7` | **changed** (was `6`) |

Related, not a method: the `Viewport.scaling_3d_mode` property hint now lists
`MABA 3 (Temporal - Fast):6`, and a dedicated debug project setting exists:
`rendering/scaling_3d/dynamic_resolution/debug` (prints `[DR]` lines ~once per second).

### 1.5 Example

```gdscript
# Select the MABA 3 temporal upscaler and enable the dynamic-resolution governor.
var vp := get_viewport()
vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_MABA
vp.dynamic_resolution_enabled = true
vp.dynamic_resolution_target_fps = 0     # 0 = VSync (display refresh); > 1 = explicit FPS
vp.dynamic_resolution_min_scale = 0.35   # bottom of the 0.35..1.00 ladder (the default)
vp.dynamic_resolution_max_scale = 1.0    # ceiling (1.00 = native); Dynamic starts at Balanced 0.59

# Read the adapted internal scale (this is not the scaling_3d_scale preset).
print(vp.get_dynamic_resolution_scale())

# Same thing through RenderingServer, for any viewport RID.
RenderingServer.viewport_set_dynamic_resolution_enabled(vp.get_viewport_rid(), true)
RenderingServer.viewport_set_dynamic_resolution_scale_range(vp.get_viewport_rid(), 0.35, 1.0)
RenderingServer.viewport_set_dynamic_resolution_target_fps(vp.get_viewport_rid(), 0)
print(RenderingServer.viewport_get_dynamic_resolution_scale(vp.get_viewport_rid()))
```

Behaviour details, configuration and verification numbers:
[`docs/MABA_UPSCALER.md`](MABA_UPSCALER.md).

---

## 2. CFFI module (patch `0002`)

CFFI is a native-FFI module: it loads shared libraries and calls their functions from GDScript. It is
compiled into the **Fast Godot editor and native exports** (macOS, Linux; Windows needs
`cffi_libffi_path` at build time) — it is **not** in HTML5/WebGPU exports (`modules/cffi/config.py`
only builds for `macos`, `linuxbsd`, `windows`).

Two access styles:

- **`CFFI` is an engine singleton** (`Engine.has_singleton("CFFI") == true`), so its instance methods
  and static helpers are called as `CFFI.find_type(...)`, `CFFI.open(...)`, `CFFI.memcpy(...)`. It is
  registered as an abstract class and cannot be constructed (`CFFI.new()` is a parse error).
- All other classes are **abstract** except `StreamPeerCFFIPointer`; their instances are returned by
  the CFFI API (`RefCounted`-based, so they free themselves when unreferenced).

`CFFI` objects are plain wrappers around raw pointers; misuse (a stale or mistyped pointer, a wrong
function prototype) is undefined behaviour and can crash the game/editor. The per-class full
reference also ships as in-editor help from `modules/cffi/doc_classes/`; this section is the complete
method/property index for the API.

```gdscript
# Type lookup, allocation and value access (verified on the 4.8-rc1 editor build).
var int_type: CFFIType = CFFI.find_type("int")
print(int_type.get_size(), " ", int_type.get_alignment())   # 4 4

var value := int_type.alloc()                                # CFFIOwnedValue
value.set_value(42)
print(value.get_value())                                     # 42

# Null-terminated byte buffers for passing strings to native code.
var buf: PackedByteArray = CFFI.null_terminated_utf8_buffer("hi")

# Open a shared library and wrap a function from it.
# var lib := CFFI.open("libm.so.6")                         # CFFILibraryHandle
# var cos_fn := lib.get_function("cos", "double", ["double"])  # CFFIFunction
# var arg := CFFI.find_type("double").alloc()
# arg.set_value(0.5)
# print(cos_fn.invokev([arg]))
```

| Class | Inherits | Abstract | Summary |
|---|---|---|---|
| `CFFI` | `Object` | yes | The global FFI type scope and entrypoint for opening libraries. |
| `CFFIScope` | `RefCounted` | yes | CFFI type scopes, so that different libraries can have distinct struct definitions with the same name. |
| `CFFILibraryHandle` | `CFFIScope` | yes | Native dynamic library handle, where native functions live. |
| `CFFIFunction` | `RefCounted` | yes | Object that represents a native function pointer. |
| `CFFICallableFunction` | `CFFIFunction` | yes | A native function that invokes a user provided Callable. |
| `CFFIType` | `RefCounted` | yes | Godot class that represents an FFI type. |
| `CFFIArrayType` | `CFFIType` | yes | CFFIType specialized for array types. |
| `CFFIPointerType` | `CFFIType` | yes | CFFIType specialized for pointer types. |
| `CFFIStructType` | `CFFIType` | yes | CFFIType specialized for Struct types. |
| `CFFIPointer` | `RefCounted` | yes | FFI pointers wrapped in a RefCounted object. |
| `CFFIOwnedValue` | `CFFIPointer` | yes | Godot object that stores a pointer with managed memory, which is released automatically. |
| `CFFISpan` | `RefCounted` | yes | Object that provides access to a finite number of contiguous elements in memory. |
| `CFFIOwnedArray` | `CFFISpan` | yes | Godot object that stores an array with managed memory, which is released automatically. |
| `StreamPeerCFFIPointer` | `StreamPeerExtension` | no | A stream peer used to handle binary data streams from native pointers. |

### `CFFI`

*Inherits `Object`.* The global FFI type scope and entrypoint for opening libraries.

| Method | Signature | Description |
|---|---|---|
| `create_function` | `create_function(callable: Callable, return_type: Variant, argument_types: Array = []) -> CFFICallableFunction` | Create a new native function from a Callable and the function's prototype. |
| `define_struct` | `define_struct(name: String, fields: Dictionary) -> CFFIStructType` | Defines a new struct type. |
| `find_type` | `find_type(name: String) -> CFFIType` | Finds a type by name. |
| `get_function_at` | `get_function_at(pointer: Variant, return_type: Variant, argument_types: Array = [], is_variadic: bool = false) -> CFFIFunction` | Wraps a raw code address into a CFFIFunction that can be invoked from script. |
| `get_pointer` | `get_pointer(value: Variant) -> CFFIPointer` | Returns a pointer to the memory of value. |
| `memcmp` | `static memcmp(s1: CFFIPointer, s2: CFFIPointer, size_bytes: int) -> int` | Compares the first size_bytes from s1 against s2. |
| `memcpy` | `static memcpy(dest: CFFIPointer, src: CFFIPointer, size_bytes: int) -> CFFIPointer` | Copies size_bytes bytes of memory from src to dest. |
| `memequal` | `static memequal(s1: CFFIPointer, s2: CFFIPointer, size_bytes: int) -> bool` | Compares the first size_bytes from s1 against s2, returning whether memory pointed to by s1 and s2 contains the same first size_bytes bytes. |
| `memmove` | `static memmove(dest: CFFIPointer, src: CFFIPointer, size_bytes: int) -> CFFIPointer` | Copies size_bytes bytes of memory from src to dest. |
| `memset` | `static memset(dest: CFFIPointer, byte_value: int, size_bytes: int) -> CFFIPointer` | Writes size_bytes bytes of value byte_value to dest. |
| `null_terminated_ascii_buffer` | `static null_terminated_ascii_buffer(str: String) -> PackedByteArray` | Similar to String.to_ascii_buffer(), but adds a trailing null character so that the buffer is ready to be passed to C APIs that expect null-terminated strings. |
| `null_terminated_utf8_buffer` | `static null_terminated_utf8_buffer(str: String) -> PackedByteArray` | Similar to String.to_utf8_buffer(), but adds a trailing null character so that the buffer is ready to be passed to C APIs that expect null-terminated strings. |
| `null_terminated_utf16_buffer` | `static null_terminated_utf16_buffer(str: String) -> PackedByteArray` | Similar to String.to_utf16_buffer(), but adds a trailing null character so that the buffer is ready to be passed to C APIs that expect null-terminated strings. |
| `null_terminated_utf32_buffer` | `static null_terminated_utf32_buffer(str: String) -> PackedByteArray` | Similar to String.to_utf32_buffer(), but adds a trailing null character so that the buffer is ready to be passed to C APIs that expect null-terminated strings. |
| `null_terminated_wchar_buffer` | `static null_terminated_wchar_buffer(str: String) -> PackedByteArray` | Similar to String.to_wchar_buffer(), but adds a trailing null character so that the buffer is ready to be passed to C APIs that expect null-terminated strings. |
| `open` | `open(name_or_path: String) -> CFFILibraryHandle` | Opens a native library by its name or file path. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `scope` | `CFFIScope` | `None` | `get_scope` / `` |  |

### `CFFIScope`

*Inherits `RefCounted`.* CFFI type scopes, so that different libraries can have distinct struct definitions with the same name.

| Method | Signature | Description |
|---|---|---|
| `create_function` | `create_function(callable: Callable, return_type: Variant, argument_types: Array = []) -> CFFICallableFunction` | Create a new native function from a Callable and the function's prototype. |
| `define_struct` | `define_struct(name: String, fields: Dictionary) -> CFFIStructType` | Defines a new struct type. |
| `find_type` | `find_type(name: String) -> CFFIType` | Finds a type by name. |

### `CFFILibraryHandle`

*Inherits `CFFIScope`.* Native dynamic library handle, where native functions live.

| Method | Signature | Description |
|---|---|---|
| `get_function` | `get_function(name: String, return_type: Variant, argument_types: Array = [], is_variadic: bool = false) -> CFFIFunction` | Get the function named name from the library. |
| `get_global` | `get_global(name: String, type: Variant) -> CFFIPointer` | Get a pointer to the global variable named name from the library. |

### `CFFIFunction`

*Inherits `RefCounted`.* Object that represents a native function pointer. CFFIFunctions can be invoked from GDScript, stored in struct fields or passed as arguments.

| Method | Signature | Description |
|---|---|---|
| `invoke` | `invoke() -> Variant` | Invoke the function forwading the passed arguments. |
| `invokev` | `invokev(args: Array) -> Variant` | Invoke the function passing it all arguments in args. |

### `CFFICallableFunction`

*Inherits `CFFIFunction`.* A native function that invokes a user provided Callable. Instances of CFFICallableFunction can be created with CFFIScope.create_function(). Warning: you are responsible for keeping this instance alive while native code has access to it. Attepting to invoke a released instance from native code is undefined behavior.

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `callable` | `Callable` | `None` | `get_callable` / `set_callable` |  |

### `CFFIType`

*Inherits `RefCounted`.* Godot class that represents an FFI type.

| Method | Signature | Description |
|---|---|---|
| `alloc` | `alloc(initialize_with_zeros: bool = true) -> CFFIOwnedValue` | Allocates a new value of this type. |
| `alloc_array` | `alloc_array(size: int, initialize_with_zeros: bool = true) -> CFFIOwnedArray` | Allocates a new array with size elements of this type. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `alignment` | `int` | `None` | `get_alignment` / `` |  |
| `name` | `String` | `None` | `get_name` / `` |  |
| `size` | `int` | `None` | `get_size` / `` |  |

### `CFFIArrayType`

*Inherits `CFFIType`.* CFFIType specialized for array types.

| Method | Signature | Description |
|---|---|---|
| `from` | `static from(type: Variant, length: int) -> CFFIArrayType` | Creates a new CFFIArrayType with the specified element type and length. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `element_type` | `CFFIType` | `None` | `get_element_type` / `` |  |
| `length` | `int` | `None` | `get_length` / `` |  |

### `CFFIPointerType`

*Inherits `CFFIType`.* CFFIType specialized for pointer types.

| Method | Signature | Description |
|---|---|---|
| `from` | `static from(type: Variant) -> CFFIPointerType` | Creates a new CFFIPointerType with the specified element type. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `element_type` | `CFFIType` | `None` | `get_element_type` / `` |  |

### `CFFIStructType`

*Inherits `CFFIType`.* CFFIType specialized for Struct types.

| Method | Signature | Description |
|---|---|---|
| `offset_of` | `offset_of(field_name: StringName) -> int` | Get the offset of the field named field_name. |
| `type_of` | `type_of(field_name: StringName) -> CFFIType` | Get the type of the field named field_name. |

### `CFFIPointer`

*Inherits `RefCounted`.* FFI pointers wrapped in a RefCounted object. This class is merely a representation of raw pointers in a Godot object. Users are responsible for knowing when a pointer is valid or not and manage them accordingly. Warning: misuse of pointers may crash your application and/or the Godot editor.

| Method | Signature | Description |
|---|---|---|
| `cast_elements` | `cast_elements(element_type: Variant) -> CFFIPointer` | Get a new pointer with the same base address, but pointing to a different element type. |
| `duplicate` | `duplicate() -> CFFIOwnedValue` | Duplicate data into a new CFFIOwnedValue. |
| `duplicate_array` | `duplicate_array(size: int) -> CFFIOwnedArray` | Duplicate data into a new CFFIOwnedArray. |
| `get_field` | `get_field(field_name: StringName) -> CFFIPointer` | Get the address of a Struct or Union field named field_name. |
| `get_string_from_ascii` | `get_string_from_ascii(length: int = -1) -> String` | Get a String from this pointer, using ASCII encoding. |
| `get_string_from_utf8` | `get_string_from_utf8(length: int = -1) -> String` | Get a String from this pointer, using UTF-8 encoding. |
| `get_string_from_utf16` | `get_string_from_utf16(length: int = -1) -> String` | Get a String from this pointer, using UTF-16 encoding. |
| `get_string_from_utf32` | `get_string_from_utf32(length: int = -1) -> String` | Get a String from this pointer, using UTF-32 encoding. |
| `get_string_from_wchar` | `get_string_from_wchar(length: int = -1) -> String` | Get a String from a pointer to wchar_t. |
| `get_value` | `get_value(index: int = 0) -> Variant` | Get the value at index. |
| `offset_by` | `offset_by(offset: int) -> CFFIPointer` | Returns a new pointer pointing to the base address offset by offset elements. |
| `set_value` | `set_value(value: Variant, index: int = 0) -> bool` | Set the value at index. |
| `to_array` | `to_array(length: int) -> Array` | Get an Array with the values pointed by this pointer using get_value(). |
| `to_byte_array` | `to_byte_array(length: int) -> PackedByteArray` | Get a copy of the memory pointed by this pointer as a PackedByteArray. |
| `to_color_array` | `to_color_array(length: int) -> PackedColorArray` | Get a copy of the memory pointed by this pointer as a PackedColorArray. |
| `to_dictionary` | `to_dictionary() -> Dictionary` | Get a Dictionary representation of this value. |
| `to_float32_array` | `to_float32_array(length: int) -> PackedFloat32Array` | Get a copy of the memory pointed by this pointer as a PackedFloat32Array. |
| `to_float64_array` | `to_float64_array(length: int) -> PackedFloat64Array` | Get a copy of the memory pointed by this pointer as a PackedFloat64Array. |
| `to_int32_array` | `to_int32_array(length: int) -> PackedInt32Array` | Get a copy of the memory pointed by this pointer as a PackedInt32Array. |
| `to_int64_array` | `to_int64_array(length: int) -> PackedInt64Array` | Get a copy of the memory pointed by this pointer as a PackedInt64Array. |
| `to_vector2_array` | `to_vector2_array(length: int) -> PackedVector2Array` | Get a copy of the memory pointed by this pointer as a PackedVector2Array. |
| `to_vector3_array` | `to_vector3_array(length: int) -> PackedVector3Array` | Get a copy of the memory pointed by this pointer as a PackedVector3Array. |
| `to_vector4_array` | `to_vector4_array(length: int) -> PackedVector4Array` | Get a copy of the memory pointed by this pointer as a PackedVector4Array. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `address` | `int` | `None` | `get_address` / `` |  |
| `element_type` | `CFFIType` | `None` | `get_element_type` / `` |  |

### `CFFIOwnedValue`

*Inherits `CFFIPointer`.* Godot object that stores a pointer with managed memory, which is released automatically. This object can be allocated using CFFIType.alloc(). This object is also returned by CFFIFunctions that return struct values.

### `CFFISpan`

*Inherits `RefCounted`.* Object that provides access to a finite number of contiguous elements in memory.

| Method | Signature | Description |
|---|---|---|
| `duplicate` | `duplicate() -> CFFIOwnedArray` | Duplicate data into a new CFFIOwnedArray. |
| `from` | `static from(pointer: CFFIPointer, count: int) -> CFFISpan` | Create a new span from a pointer and a count. |
| `get_pointer` | `get_pointer(index: int) -> CFFIPointer` | Get a pointer for the element at index. |
| `get_string_from_ascii` | `get_string_from_ascii() -> String` | Get a String from this span, using ASCII encoding. |
| `get_string_from_utf8` | `get_string_from_utf8() -> String` | Get a String from this span, using UTF-8 encoding. |
| `get_string_from_utf16` | `get_string_from_utf16() -> String` | Get a String from this span, using UTF-16 encoding. |
| `get_string_from_utf32` | `get_string_from_utf32() -> String` | Get a String from this span, using UTF-32 encoding. |
| `get_string_from_wchar` | `get_string_from_wchar() -> String` | Get a String from a span of wchar_t. |
| `get_value` | `get_value(index: int) -> Variant` | Get the value at index. |
| `is_empty` | `is_empty() -> bool` | Returns true if the span has no elements. |
| `set_value` | `set_value(index: int, value: Variant) -> bool` | Sets the value at index. |
| `subspan` | `subspan(from: int, count: int = -1) -> CFFISpan` | Returns part of the span from the position from with count elements. |
| `to_array` | `to_array() -> Array` | Get an Array with the values of this span using get_value(). |
| `to_byte_array` | `to_byte_array() -> PackedByteArray` | Get a copy of the memory of the span as a PackedByteArray. |
| `to_color_array` | `to_color_array() -> PackedColorArray` | Get a copy of the memory of the span as a PackedColorArray. |
| `to_float32_array` | `to_float32_array() -> PackedFloat32Array` | Get a copy of the memory of the span as a PackedFloat32Array. |
| `to_float64_array` | `to_float64_array() -> PackedFloat64Array` | Get a copy of the memory of the span as a PackedFloat64Array. |
| `to_int32_array` | `to_int32_array() -> PackedInt32Array` | Get a copy of the memory of the span as a PackedInt32Array. |
| `to_int64_array` | `to_int64_array() -> PackedInt64Array` | Get a copy of the memory of the span as a PackedInt64Array. |
| `to_vector2_array` | `to_vector2_array() -> PackedVector2Array` | Get a copy of the memory of the span as a PackedVector2Array. |
| `to_vector3_array` | `to_vector3_array() -> PackedVector3Array` | Get a copy of the memory of the span as a PackedVector3Array. |
| `to_vector4_array` | `to_vector4_array() -> PackedVector4Array` | Get a copy of the memory of the span as a PackedVector4Array. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `data` | `CFFIPointer` | `None` | `get_data` / `` |  |
| `element_type` | `CFFIType` | `None` | `get_element_type` / `` |  |
| `length` | `int` | `None` | `get_length` / `` |  |
| `size_bytes` | `int` | `None` | `get_size_bytes` / `` |  |

### `CFFIOwnedArray`

*Inherits `CFFISpan`.* Godot object that stores an array with managed memory, which is released automatically. This object can be allocated using CFFIType.alloc_array(). This object is also returned by CFFIFunctions that return array values.

### `StreamPeerCFFIPointer`

*Inherits `StreamPeerExtension`.* A stream peer used to handle binary data streams from native pointers. A StreamPeerCFFIPointer object keeps an internal cursor which is the offset in bytes to the start of the buffer. Get and put operations are performed at the cursor position and will move the cursor accordingly.

| Method | Signature | Description |
|---|---|---|
| `clear` | `clear()` | Clears the data contained in and resets the cursor. |
| `get_position` | `get_position() -> int` | Returns the current cursor position. |
| `seek` | `seek(position: int)` | Moves the cursor to the specified position. |

| Property | Type | Default | Accessors (ClassDB methods) | Description |
|---|---|---|---|---|
| `pointer` | `CFFIPointer` | `None` | `get_pointer` / `set_pointer` |  |
| `size` | `int` | `0` | `get_size` / `set_size` |  |
| `size_in_bytes` | `int` | `0` | `get_size_in_bytes` / `set_size_in_bytes` |  |

---

## 3. Layers with no GDScript API

| layer | What it adds | GDScript surface |
|---|---|---|
| `0001-modules-grit` | Grit AOT GDScript→C++ compiler, editor plugin, toolchain provisioner | none — editor-side tooling, export plugin and settings only |
| `0003-web-html5-fast-export` | HTML5 Fast export platform, web hooks (occlusion culling, threads fix, refresh-rate probe) | none — platform/export options and project settings only |
| `0004-webgpu-driver` | WebGPU RenderingDevice driver | none — rendering driver internals; debug project settings (`rendering/webgpu/debug_frames`, `rendering/webgpu/hitch_log_ms`, `rendering/webgpu/disable_batching`) |
| `0006-thirdparty-vendored` | Tint, SPIRV-Tools, MABA license files | none |
| `0007-tools-fixtures-docs` | build/export tooling, test project, docs | none |
| `0099-misc` | icons/splash, macOS export plugin options, debug-symbol export | none — export-preset options only |

The engine additions outside `0005` are project settings, export options and editor plugins, not
GDScript methods/properties/classes, so they are out of scope for this list.

## 4. Class-reference text

The shipped class reference (the editor's F1 help) for this API was rewritten with the faithful
contract: `Viewport.dynamic_resolution_*` / `get_dynamic_resolution_scale()`,
`RenderingServer.viewport_*dynamic_resolution*()` and the five
`ProjectSettings.rendering/scaling_3d/dynamic_resolution/*` entries now describe the upstream MABA
ladder (0.35..1.00), the Balanced start rung, the VSync default target (explicit FPS opt-in) and the
GPU-only timing input. The CFFI module docs (`modules/cffi/doc_classes/`) match its ClassDB dump exactly.

## 5. How this list was produced

Every `ClassDB` registration added by the stack was found by diffing the stack tree against the
pinned upstream commit and filtering the registration macros; the documented class API was diffed
separately. The signatures, defaults, accessors and instantiable flags below were then read from the
**shipping editor's ClassDB**, so this list matches the editor binary rather than the source alone.

```sh
# 1) API documentation changed by the stack vs the pinned base commit.
git -C /tmp/godot48-rc1 diff --name-status 7c97c297793 -- doc/classes

# 2) Every ClassDB registration added by the stack (methods, properties,
#    enum constants, signals) outside the vendored third-party sources.
git -C /tmp/godot48-rc1 diff 7c97c297793 -- \
    servers/ scene/ core/ modules/ platform/ editor/ drivers/ \
  | grep -E '^\+.*(ClassDB::bind_method|ClassDB::bind_static_method|ADD_PROPERTY|ADD_SIGNAL|BIND_ENUM_CONSTANT|BIND_CONSTANT)'

# 3) Dump the built editor's ClassDB for the classes above (source of the tables).
#    Project dir: any Godot project; /tmp/gd-api-dump in this session.
~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot --headless \
    --path /tmp/gd-api-dump --script dump_api.gd
```

The dump script filters `ClassDB` for the `Viewport` / `RenderingServer` dynamic-resolution members
and for every class whose name starts with `CFFI` (plus `StreamPeerCFFIPointer`), then records methods
(with args/defaults/return), properties (with getter/setter), signals, integer constants and enums.

```gdscript
extends SceneTree

func _m(cls: String, needle: String) -> Array:
    var out: Array = []
    for m in ClassDB.class_get_method_list(cls, true):
        if String(m.get("name", "")).contains(needle):
            out.append(m)
    return out

func _p(cls: String, prefix: String) -> Array:
    var out: Array = []
    for p in ClassDB.class_get_property_list(cls, true):
        if String(p.get("name", "")).begins_with(prefix):
            var d: Dictionary = p.duplicate()
            d["getter"] = ClassDB.class_get_property_getter(cls, p["name"])
            d["setter"] = ClassDB.class_get_property_setter(cls, p["name"])
            out.append(d)
    return out

func _dump_class(cls: String) -> Dictionary:
    var props: Array = []
    for p in ClassDB.class_get_property_list(cls, true):
        var d: Dictionary = p.duplicate()
        d["getter"] = ClassDB.class_get_property_getter(cls, p["name"])
        d["setter"] = ClassDB.class_get_property_setter(cls, p["name"])
        props.append(d)
    return {
        "class": cls,
        "instantiable": ClassDB.can_instantiate(cls),
        "methods": ClassDB.class_get_method_list(cls, true),
        "properties": props,
        "signals": ClassDB.class_get_signal_list(cls, true),
        "constants": ClassDB.class_get_integer_constant_list(cls, true),
        "enums": ClassDB.class_get_enum_list(cls, true),
    }

func _initialize() -> void:
    var out := {
        "engine": Engine.get_version_info(),
        "viewport": {
            "methods": _m("Viewport", "dynamic_resolution"),
            "properties": _p("Viewport", "dynamic_resolution"),
        },
        "rendering_server": {
            "methods": _m("RenderingServer", "viewport_"),
            "constants": ClassDB.class_get_integer_constant_list("RenderingServer", true),
        },
        "cffi": [],
    }
    for c in ClassDB.get_class_list():
        var n := String(c)
        if n.begins_with("CFFI") or n == "StreamPeerCFFIPointer":
            out["cffi"].append(_dump_class(n))
    var f := FileAccess.open("res://api_dump.json", FileAccess.WRITE)
    f.store_string(JSON.stringify(out, "  "))
    f.close()
    quit()
```

Verified 2026-12-03 against the `4.8.rc.custom_build.7c97c2977` editor; the later 2026-12-03
GPU-time driver change adds no ClassDB surface, so this list is unchanged by it.

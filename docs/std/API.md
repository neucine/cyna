# Cyna standard library API

_Generated from Cyna source by `cyna doc`._

## `std.embedded.arch`

Shared architecture-level types.

### Types

#### `InterruptState`

```cyna
pub struct InterruptState
```

**Fields**

- `pub raw: usize`

## `std.embedded.arch.barrier`

Compiler and memory barriers.

### Functions

##### `compiler_fence`

```cyna
fn compiler_fence(): void
```

##### `memory_fence`

```cyna
fn memory_fence(): void
```

## `std.embedded.arch.cpu`

Architecture-specific CPU hints and idle operations.

### Functions

##### `relax`

```cyna
fn relax(): void
```

##### `halt`

```cyna
fn halt(): void
```

##### `wait_for_interrupt`

```cyna
fn wait_for_interrupt(): void
```

## `std.embedded.mmio`

Memory-mapped register accessors and typed wrappers.

### Types

#### `Reg32`

```cyna
type Reg32<T> = Reg<T, u32>;
```

#### `Reg64`

```cyna
type Reg64<T> = Reg<T, u64>;
```

#### `Reg32RO`

```cyna
type Reg32RO<T> = ReadOnlyReg<T, u32>;
```

#### `Reg64RO`

```cyna
type Reg64RO<T> = ReadOnlyReg<T, u64>;
```

#### `Reg32WO`

```cyna
type Reg32WO<T> = WriteOnlyReg<T, u32>;
```

#### `Reg64WO`

```cyna
type Reg64WO<T> = WriteOnlyReg<T, u64>;
```

#### `Reg32W1C`

```cyna
type Reg32W1C<T> = WriteOneToClearReg<T, u32>;
```

#### `Reg64W1C`

```cyna
type Reg64W1C<T> = WriteOneToClearReg<T, u64>;
```

#### `Reg`

```cyna
pub struct Reg<T, Raw>
```

**Fields**

- `pub addr: usize`

**Methods**

##### `Reg.raw_ptr`

```cyna
fn raw_ptr(self: Reg<T, Raw>): *volatile Raw
```

##### `Reg.typed_ptr`

```cyna
fn typed_ptr(self: Reg<T, Raw>): *volatile T
```

##### `Reg.read_raw`

```cyna
fn read_raw(self: Reg<T, Raw>): Raw
```

##### `Reg.write_raw`

```cyna
fn write_raw(self: Reg<T, Raw>, value: Raw): void
```

##### `Reg.read`

```cyna
fn read(self: Reg<T, Raw>): T
```

##### `Reg.write`

```cyna
fn write(self: Reg<T, Raw>, value: T): void
```

##### `Reg.modify`

```cyna
fn modify(self: Reg<T, Raw>, patch: (&T) => void): void
```

##### `Reg.modify_raw`

```cyna
fn modify_raw(self: Reg<T, Raw>, preserve_mask: Raw, set_bits: Raw): void
```

##### `Reg.write_raw_masked`

```cyna
fn write_raw_masked(self: Reg<T, Raw>, preserve_mask: Raw, set_bits: Raw): void
```

##### `Reg.set_raw_bits`

```cyna
fn set_raw_bits(self: Reg<T, Raw>, mask: Raw): void
```

##### `Reg.update_raw_bits`

```cyna
fn update_raw_bits(self: Reg<T, Raw>, clear_mask: Raw, set_mask: Raw): void
```

##### `Reg.clear_raw_bits`

```cyna
fn clear_raw_bits(self: Reg<T, Raw>, mask: Raw): void
```

#### `ReadOnlyReg`

```cyna
pub struct ReadOnlyReg<T, Raw>
```

**Fields**

- `pub addr: usize`

**Methods**

##### `ReadOnlyReg.raw_ptr`

```cyna
fn raw_ptr(self: ReadOnlyReg<T, Raw>): *volatile Raw
```

##### `ReadOnlyReg.typed_ptr`

```cyna
fn typed_ptr(self: ReadOnlyReg<T, Raw>): *volatile T
```

##### `ReadOnlyReg.read_raw`

```cyna
fn read_raw(self: ReadOnlyReg<T, Raw>): Raw
```

##### `ReadOnlyReg.read`

```cyna
fn read(self: ReadOnlyReg<T, Raw>): T
```

#### `WriteOnlyReg`

```cyna
pub struct WriteOnlyReg<T, Raw>
```

**Fields**

- `pub addr: usize`

**Methods**

##### `WriteOnlyReg.raw_ptr`

```cyna
fn raw_ptr(self: WriteOnlyReg<T, Raw>): *volatile Raw
```

##### `WriteOnlyReg.typed_ptr`

```cyna
fn typed_ptr(self: WriteOnlyReg<T, Raw>): *volatile T
```

##### `WriteOnlyReg.write_raw`

```cyna
fn write_raw(self: WriteOnlyReg<T, Raw>, value: Raw): void
```

##### `WriteOnlyReg.write`

```cyna
fn write(self: WriteOnlyReg<T, Raw>, value: T): void
```

#### `WriteOneToClearReg`

```cyna
pub struct WriteOneToClearReg<T, Raw>
```

**Fields**

- `pub addr: usize`

**Methods**

##### `WriteOneToClearReg.clear`

```cyna
fn clear(self: WriteOneToClearReg<T, Raw>, mask: Raw): void
```

### Functions

##### `reg`

```cyna
fn reg<T, Raw>(addr: usize): Reg<T, Raw>
```

##### `reg32`

```cyna
fn reg32<T>(addr: usize): Reg<T, u32>
```

##### `reg64`

```cyna
fn reg64<T>(addr: usize): Reg<T, u64>
```

##### `byte_write_view`

```cyna
fn byte_write_view<T>(register: WriteOnlyReg<T, u32>): WriteOnlyReg<u8, u8>
```

##### `byte_read_view`

```cyna
fn byte_read_view<T>(register: ReadOnlyReg<T, u32>): ReadOnlyReg<u8, u8>
```

##### `read_only`

```cyna
fn read_only<T, Raw>(addr: usize): ReadOnlyReg<T, Raw>
```

##### `reg32_ro`

```cyna
fn reg32_ro<T>(addr: usize): ReadOnlyReg<T, u32>
```

##### `reg64_ro`

```cyna
fn reg64_ro<T>(addr: usize): ReadOnlyReg<T, u64>
```

##### `write_only`

```cyna
fn write_only<T, Raw>(addr: usize): WriteOnlyReg<T, Raw>
```

##### `reg32_wo`

```cyna
fn reg32_wo<T>(addr: usize): WriteOnlyReg<T, u32>
```

##### `reg64_wo`

```cyna
fn reg64_wo<T>(addr: usize): WriteOnlyReg<T, u64>
```

##### `write_one_to_clear`

```cyna
fn write_one_to_clear<T, Raw>(addr: usize): WriteOneToClearReg<T, Raw>
```

##### `write_one_to_clear_view`

```cyna
fn write_one_to_clear_view<T, Raw>(register: WriteOnlyReg<T, Raw>): WriteOneToClearReg<T, Raw>
```

## `std.embedded.hal`

Common hardware abstraction errors.

### Types

#### `HalError`

```cyna
pub enum HalError: i32
```

- `unsupported = 0`
- `busy`
- `timeout`
- `invalid_config`
- `bus`
- `arbitration_lost`
- `no_ack`
- `overrun`
- `underrun`

## `std.embedded.hal.gpio`

GPIO pin state and protocols.

### Types

#### `PinState`

```cyna
pub enum PinState
```

- `low`
- `high`

#### `OutputPin`

```cyna
pub protocol OutputPin
```

##### `OutputPin.set_high`

```cyna
fn set_high(self: &Self): void ! HalError
```

##### `OutputPin.set_low`

```cyna
fn set_low(self: &Self): void ! HalError
```

##### `OutputPin.set_state`

```cyna
fn set_state(self: &Self, state: PinState): void ! HalError
```


#### `InputPin`

```cyna
pub protocol InputPin
```

##### `InputPin.is_high`

```cyna
fn is_high(self: &Self): bool ! HalError
```

##### `InputPin.is_low`

```cyna
fn is_low(self: &Self): bool ! HalError
```


#### `StatefulOutputPin`

```cyna
pub protocol StatefulOutputPin
```

##### `StatefulOutputPin.is_set_high`

```cyna
fn is_set_high(self: &Self): bool ! HalError
```

##### `StatefulOutputPin.is_set_low`

```cyna
fn is_set_low(self: &Self): bool ! HalError
```


#### `ToggleOutputPin`

```cyna
pub protocol ToggleOutputPin
```

##### `ToggleOutputPin.toggle`

```cyna
fn toggle(self: &Self): void ! HalError
```


## `std.embedded.hal.uart`

UART byte and buffer protocols.

### Types

#### `ByteWrite`

```cyna
pub protocol ByteWrite
```

##### `ByteWrite.write_byte`

```cyna
fn write_byte(self: &Self, byte: u8): void ! HalError
```


#### `ByteRead`

```cyna
pub protocol ByteRead
```

##### `ByteRead.read_byte`

```cyna
fn read_byte(self: &Self): u8 ! HalError
```


#### `ByteFlush`

```cyna
pub protocol ByteFlush
```

##### `ByteFlush.flush`

```cyna
fn flush(self: &Self): void ! HalError
```


#### `ByteWriteReady`

```cyna
pub protocol ByteWriteReady
```

##### `ByteWriteReady.can_write`

```cyna
fn can_write(self: &Self): bool ! HalError
```


#### `ByteReadReady`

```cyna
pub protocol ByteReadReady
```

##### `ByteReadReady.can_read`

```cyna
fn can_read(self: &Self): bool ! HalError
```


#### `UartWrite`

```cyna
pub protocol UartWrite
```

##### `UartWrite.write_byte`

```cyna
fn write_byte(self: &Self, byte: u8): void ! HalError
```

##### `UartWrite.flush`

```cyna
fn flush(self: &Self): void ! HalError
```


#### `UartRead`

```cyna
pub protocol UartRead
```

##### `UartRead.read_byte`

```cyna
fn read_byte(self: &Self): u8 ! HalError
```


## `std.embedded.hal.spi`

Byte-oriented, full-duplex SPI bus contract.

### Types

#### `SpiTransfer`

```cyna
pub protocol SpiTransfer
```

##### `SpiTransfer.transfer`

```cyna
fn transfer(self: &Self, tx: []const u8, rx: []u8): void ! HalError
```


## `std.embedded.hal.i2c`

Seven-bit I²C controller transaction contract.

### Types

#### `I2cBus`

```cyna
pub protocol I2cBus
```

##### `I2cBus.write_read`

```cyna
fn write_read(self: &Self, address: u8, write: []const u8, read: []u8): void ! HalError
```


## `std.prelude`

Autoloaded language prelude, protocols, strings, and collections.

### Types

#### `Utf8Issue`

```cyna
pub struct Utf8Issue
```

**Fields**

- `pub offset: usize`
- `pub reason: Utf8Error`

#### `Chars`

```cyna
pub struct Chars
```

**Methods**

##### `Chars.iter`

```cyna
fn iter(self: &const Chars): CharsIter
```

##### `Chars.iter_has_next`

```cyna
fn iter_has_next(self: &const Chars, state: &const CharsIter): bool
```

##### `Chars.iter_next`

```cyna
fn iter_next(self: &const Chars, state: &CharsIter): usize
```

##### `Chars.iter_item`

```cyna
fn iter_item(self: &const Chars, cursor: usize): char
```

#### `CharsIter`

```cyna
pub struct CharsIter
```

#### `List`

```cyna
pub struct List<T>
```

**Fields**

- `pub storage: [:]T`
- `pub capacity: usize`

**Methods**

##### `List.len`

```cyna
fn len(self: &const List<T>): usize
```

##### `List.is_empty`

```cyna
fn is_empty(self: &const List<T>): bool
```

##### `List.clear`

```cyna
fn clear(self: &List<T>): void
```

##### `List.reserve`

```cyna
fn reserve(self: &List<T>, capacity: usize): void
```

##### `List.push`

```cyna
fn push(self: &List<T>, value: T): void
```

##### `List.pop`

```cyna
fn pop(self: &List<T>): T
```

##### `List.pop_optional`

```cyna
fn pop_optional(self: &List<T>): ?T
```

##### `List.get_mut`

```cyna
fn get_mut(self: &List<T>, index: usize): &T
```

##### `List.view`

```cyna
fn view(self: &const List<T>): []const T
```

##### `List.view_mut`

```cyna
fn view_mut(self: &List<T>): []T
```

##### `List.index`

```cyna
fn index(self: &const List<T>, index: usize): &const T
```

##### `List.index_set`

```cyna
fn index_set(self: &List<T>, index: usize, value: T): void
```

##### `List.iter`

```cyna
fn iter(self: &const List<T>): ListIter<T>
```

##### `List.iter_has_next`

```cyna
fn iter_has_next(self: &const List<T>, state: &const ListIter<T>): bool
```

##### `List.iter_next`

```cyna
fn iter_next(self: &const List<T>, state: &ListIter<T>): usize
```

##### `List.iter_item`

```cyna
fn iter_item(self: &const List<T>, cursor: usize): &const T
```

#### `ListIter`

```cyna
pub struct ListIter<T>
```

**Fields**

- `pub length: usize`
- `pub index: usize`

#### `Set`

```cyna
pub struct Set<T: Equal & Hash>
```

**Fields**

- `pub slots: [;]T`
- `pub count: usize`
- `pub capacity: usize`

**Methods**

##### `Set.len`

```cyna
fn len(self: &const Set<T>): usize
```

##### `Set.is_empty`

```cyna
fn is_empty(self: &const Set<T>): bool
```

##### `Set.clear`

```cyna
fn clear(self: &Set<T>): void
```

##### `Set.contains`

```cyna
fn contains(self: &const Set<T>, value: T): bool
```

##### `Set.add`

```cyna
fn add(self: &Set<T>, value: T): void
```

##### `Set.remove`

```cyna
fn remove(self: &Set<T>, value: T): bool
```

##### `Set.index`

```cyna
fn index(self: &const Set<T>, index: usize): &const T
```

##### `Set.iter`

```cyna
fn iter(self: &const Set<T>): SetIter<T>
```

##### `Set.iter_has_next`

```cyna
fn iter_has_next(self: &const Set<T>, state: &const SetIter<T>): bool
```

##### `Set.iter_next`

```cyna
fn iter_next(self: &const Set<T>, state: &SetIter<T>): usize
```

##### `Set.iter_item`

```cyna
fn iter_item(self: &const Set<T>, cursor: usize): &const T
```

#### `SetIter`

```cyna
pub struct SetIter<T>
```

**Fields**

- `pub index: usize`

#### `SlotMapKey`

```cyna
pub struct SlotMapKey
```

**Fields**

- `pub index: usize`
- `pub generation: usize`

#### `SlotMap`

```cyna
pub struct SlotMap<T>
```

**Fields**

- `pub slots: [;]T`
- `pub generations: [:]usize`
- `pub count: usize`
- `pub capacity: usize`

**Methods**

##### `SlotMap.len`

```cyna
fn len(self: &const SlotMap<T>): usize
```

##### `SlotMap.is_empty`

```cyna
fn is_empty(self: &const SlotMap<T>): bool
```

##### `SlotMap.reserve`

```cyna
fn reserve(self: &SlotMap<T>, capacity: usize): void
```

##### `SlotMap.clear`

```cyna
fn clear(self: &SlotMap<T>): void
```

##### `SlotMap.contains`

```cyna
fn contains(self: &const SlotMap<T>, key: SlotMapKey): bool
```

##### `SlotMap.insert`

```cyna
fn insert(self: &SlotMap<T>, value: T): SlotMapKey
```

##### `SlotMap.remove`

```cyna
fn remove(self: &SlotMap<T>, key: SlotMapKey): ?T
```

#### `MapEntry`

```cyna
pub struct MapEntry<K, V>
```

**Fields**

- `pub key: K`
- `pub value: V`

#### `MapKeys`

```cyna
pub struct MapKeys<K, V>
```

**Fields**

- `pub slots: [;]K`
- `pub count: usize`
- `pub capacity: usize`

**Methods**

##### `MapKeys.len`

```cyna
fn len(self: &const MapKeys<K, V>): usize
```

##### `MapKeys.index`

```cyna
fn index(self: &const MapKeys<K, V>, index: usize): &const K
```

##### `MapKeys.iter`

```cyna
fn iter(self: &const MapKeys<K, V>): MapKeysIter<K, V>
```

##### `MapKeys.iter_has_next`

```cyna
fn iter_has_next(self: &const MapKeys<K, V>, state: &const MapKeysIter<K, V>): bool
```

##### `MapKeys.iter_next`

```cyna
fn iter_next(self: &const MapKeys<K, V>, state: &MapKeysIter<K, V>): usize
```

##### `MapKeys.iter_item`

```cyna
fn iter_item(self: &const MapKeys<K, V>, cursor: usize): &const K
```

#### `MapKeysIter`

```cyna
pub struct MapKeysIter<K, V>
```

**Fields**

- `pub index: usize`

#### `MapValues`

```cyna
pub struct MapValues<K, V>
```

**Fields**

- `pub slots: [;]V`
- `pub count: usize`
- `pub capacity: usize`

**Methods**

##### `MapValues.len`

```cyna
fn len(self: &const MapValues<K, V>): usize
```

##### `MapValues.index`

```cyna
fn index(self: &const MapValues<K, V>, index: usize): &const V
```

##### `MapValues.iter`

```cyna
fn iter(self: &const MapValues<K, V>): MapValuesIter<K, V>
```

##### `MapValues.iter_has_next`

```cyna
fn iter_has_next(self: &const MapValues<K, V>, state: &const MapValuesIter<K, V>): bool
```

##### `MapValues.iter_next`

```cyna
fn iter_next(self: &const MapValues<K, V>, state: &MapValuesIter<K, V>): usize
```

##### `MapValues.iter_item`

```cyna
fn iter_item(self: &const MapValues<K, V>, cursor: usize): &const V
```

#### `MapValuesIter`

```cyna
pub struct MapValuesIter<K, V>
```

**Fields**

- `pub index: usize`

#### `Map`

```cyna
pub struct Map<K: Equal & Hash, V>
```

**Fields**

- `pub slots: [;]MapEntry<K, V>`
- `pub count: usize`
- `pub capacity: usize`

**Methods**

##### `Map.len`

```cyna
fn len(self: &const Map<K, V>): usize
```

##### `Map.is_empty`

```cyna
fn is_empty(self: &const Map<K, V>): bool
```

##### `Map.clear`

```cyna
fn clear(self: &Map<K, V>): void
```

##### `Map.find_index`

```cyna
fn find_index(self: &const Map<K, V>, key: K): ?usize
```

##### `Map.contains`

```cyna
fn contains(self: &const Map<K, V>, key: K): bool
```

##### `Map.remove`

```cyna
fn remove(self: &Map<K, V>, key: K): ?V
```

##### `Map.keys`

```cyna
fn keys(self: &const Map<K, V>): MapKeys<K, V>
```

##### `Map.values`

```cyna
fn values(self: &const Map<K, V>): MapValues<K, V>
```

##### `Map.index`

```cyna
fn index(self: &const Map<K, V>, key: K): &const V
```

##### `Map.index_set`

```cyna
fn index_set(self: &Map<K, V>, key: K, value: V): void
```

##### `Map.iter`

```cyna
fn iter(self: &const Map<K, V>): MapIter
```

##### `Map.iter_has_next`

```cyna
fn iter_has_next(self: &const Map<K, V>, state: &const MapIter): bool
```

##### `Map.iter_next`

```cyna
fn iter_next(self: &const Map<K, V>, state: &MapIter): usize
```

##### `Map.iter_item`

```cyna
fn iter_item(self: &const Map<K, V>, cursor: usize): &const MapEntry<K, V>
```

#### `MapIter`

```cyna
pub struct MapIter
```

**Fields**

- `pub index: usize`

#### `Utf8Error`

```cyna
pub enum Utf8Error: i32
```

- `invalid_leading_byte = 0`
- `invalid_continuation_byte`
- `truncated_sequence`
- `overlong_encoding`
- `surrogate_code_point`
- `code_point_out_of_range`

#### `SliceError`

```cyna
pub enum SliceError: i32
```

- `invalid_boundary = 0`

#### `Ordering`

```cyna
pub enum Ordering
```

- `less`
- `equal`
- `greater`

#### `ParseError`

```cyna
pub enum ParseError: i32
```

- `invalid = 0`
- `overflow`

#### `Equal`

```cyna
pub protocol Equal
```

##### `Equal.equal`

```cyna
fn equal(self: &const Self, other: &const Self): bool
```


#### `Order`

```cyna
pub protocol Order
```

##### `Order.compare`

```cyna
fn compare(self: &const Self, other: &const Self): Ordering
```


#### `Hash`

```cyna
pub protocol Hash
```

##### `Hash.hash`

```cyna
fn hash(self: &const Self): u64
```


#### `Clone`

```cyna
pub protocol Clone
```

##### `Clone.clone`

```cyna
fn clone(self: &const Self): Self
```


#### `SharedHandle`

```cyna
pub protocol SharedHandle
```

- `type Handle;`
##### `SharedHandle.retain`

```cyna
fn retain(handle: Handle): Handle
```

##### `SharedHandle.release`

```cyna
fn release(handle: Handle): void
```


#### `ToString`

```cyna
pub protocol ToString
```

##### `ToString.to_string`

```cyna
fn to_string(self: &const Self): string
```


#### `FromString`

```cyna
pub protocol FromString
```

- `type Error;`
##### `FromString.from_string`

```cyna
fn from_string(text: string): Self ! Error
```


#### `Default`

```cyna
pub protocol Default
```

##### `Default.default`

```cyna
fn default(): Self
```


### Functions

##### `print_string`

```cyna
fn print_string(value: string): void
```

##### `print_int`

```cyna
fn print_int(value: i64, signed: bool): void
```

##### `print_bool`

```cyna
fn print_bool(value: bool): void
```

##### `print_newline`

```cyna
fn print_newline(): void
```

##### `eprint_string`

```cyna
fn eprint_string(value: string): void
```

##### `eprint_int`

```cyna
fn eprint_int(value: i64, signed: bool): void
```

##### `eprint_bool`

```cyna
fn eprint_bool(value: bool): void
```

##### `eprint_newline`

```cyna
fn eprint_newline(): void
```

##### `int_to_string`

```cyna
fn int_to_string(value: i64, signed: bool): string
```

##### `bool_to_string`

```cyna
fn bool_to_string(value: bool): string
```

##### `panic`

```cyna
fn panic(message: string): void
```

##### `print`

```cyna
fn print<T>(value: T): void
```

##### `println`

```cyna
fn println<T>(value: T): void
```

##### `eprint`

```cyna
fn eprint<T>(value: T): void
```

##### `eprintln`

```cyna
fn eprintln<T>(value: T): void
```

##### `assert`

```cyna
fn assert(condition: bool): void
```

##### `owned_from_raw`

```cyna
fn owned_from_raw<T>(raw: *T): T
```

##### `list`

```cyna
fn list<T>(): List<T>
```

##### `list_from`

```cyna
fn list_from<T>(items: [:]T): List<T>
```

##### `set`

```cyna
fn set<T: Equal & Hash>(): Set<T>
```

##### `slot_map`

```cyna
fn slot_map<T>(): SlotMap<T>
```

##### `map`

```cyna
fn map<K: Equal & Hash, V>(): Map<K, V>
```

## `std.alloc`

Root allocator hooks for hosted Cyna programs.

### Types

#### `RootAllocator`

```cyna
pub c struct RootAllocator
```

**Fields**

- `pub ctx: *c_void`
- `pub alloc_fn: c fn(*c_void, c_size_t): *c_void`
- `pub realloc_fn: c fn(*c_void, *c_void, c_size_t): *c_void`
- `pub free_fn: c fn(*c_void, *c_void): void`

### Functions

##### `install_root_allocator`

```cyna
fn install_root_allocator(allocator: RootAllocator): void
```

##### `init_bump_root`

```cyna
fn init_bump_root(heap: []u8): void
```

##### `clear_root`

```cyna
fn clear_root(): void
```

##### `has_root`

```cyna
fn has_root(): bool
```

## `std.testing`

Assertions and failure helpers for inline tests.

### Types

#### `TestError`

```cyna
pub enum TestError
```

- `failed = 0`

### Functions

##### `fail`

```cyna
fn fail(): void ! TestError
```

##### `expect`

```cyna
fn expect(value: bool): void ! TestError
```

##### `expect_eq`

```cyna
fn expect_eq<T>(actual: T, expected: T): void ! TestError
```

## `std.slice`

Slice search, copy, fill, and sorting utilities.

### Types

#### `SearchResult`

```cyna
pub struct SearchResult
```

**Fields**

- `pub index: usize`
- `pub found: bool`

#### `CopyError`

```cyna
pub enum CopyError: i32
```

- `destination_too_small = 0`

#### `Stability`

```cyna
pub enum Stability
```

- `stable`
- `unstable`

### Functions

##### `swap`

```cyna
fn swap<T>(items: []T, left: usize, right: usize): void
```

##### `binary_search`

```cyna
fn binary_search<T: Order>(items: []const T, value: &const T): SearchResult
```

##### `binary_search_by`

```cyna
fn binary_search_by<T>(items: []const T, value: &const T, compare: fn(&const T, &const T): Ordering): SearchResult
```

##### `index_of`

```cyna
fn index_of<T: Equal>(haystack: []const T, needle: []const T): ?usize
```

##### `contains`

```cyna
fn contains<T: Equal>(haystack: []const T, needle: []const T): bool
```

##### `starts_with`

```cyna
fn starts_with<T: Equal>(haystack: []const T, prefix: []const T): bool
```

##### `ends_with`

```cyna
fn ends_with<T: Equal>(haystack: []const T, suffix: []const T): bool
```

##### `fill`

```cyna
fn fill(dest: []u8, value: u8): void
```

##### `zero`

```cyna
fn zero(dest: []u8): void
```

##### `copy_into`

```cyna
fn copy_into(dest: []u8, source: []const u8): void ! CopyError
```

##### `sort`

```cyna
fn sort<T: Order>(items: []T, stability: Stability): void
```

##### `sort_by`

```cyna
fn sort_by<T>(items: []T, compare: fn(&const T, &const T): Ordering, stability: Stability): void
```

## `std.simd`

Portable numeric vectors and Boolean masks.

### Functions

##### `abs`

```cyna
fn abs<T, const N: usize>(value: vector<T, N>): vector<T, N>
```

Computes the absolute value of each numeric lane.
Traps if a signed integer lane contains the minimum value of its type.

##### `min`

```cyna
fn min<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>
```

Compares corresponding lanes and returns the smaller value.
For floating-point lanes, a NaN in either input produces NaN, and
`min(-0.0, 0.0)` returns `-0.0`.

##### `max`

```cyna
fn max<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>
```

Compares corresponding lanes and returns the larger value.
For floating-point lanes, a NaN in either input produces NaN, and
`max(-0.0, 0.0)` returns `0.0`.

##### `sqrt`

```cyna
fn sqrt<T, const N: usize>(value: vector<T, N>): vector<T, N>
```

Computes the square root of each `f32` or `f64` lane.
Negative inputs produce NaN, and signed zero is preserved.

##### `mul_add`

```cyna
fn mul_add<T, const N: usize>(a: vector<T, N>, b: vector<T, N>, c: vector<T, N>): vector<T, N>
```

Computes `a * b + c` for each `f32` or `f64` lane with one rounding.
Writing `a * b + c` instead rounds the product before adding `c`.

##### `permute`

```cyna
fn permute<T, const N: usize>(value: vector<T, N>, indices: [N]usize): vector<T, N>
```

Rearranges the lanes of a numeric vector or mask.
`indices` must be a literal list with one compile-time, in-range index
for each output lane.

##### `shuffle`

```cyna
fn shuffle<T, const N: usize>(left: vector<T, N>, right: vector<T, N>, indices: [N]usize): vector<T, N>
```

Combines and rearranges lanes from two numeric vectors or masks.
Indices `0` through `N - 1` select lanes from `left`; `N` through
`2 * N - 1` select lanes from `right`. The index list must contain one
compile-time, in-range index for each output lane.

##### `any`

```cyna
fn any<const N: usize>(value: mask<N>): bool
```

Returns `true` when at least one lane of a mask is true.

##### `all`

```cyna
fn all<const N: usize>(value: mask<N>): bool
```

Returns `true` when every lane of a mask is true.

##### `reduce_add`

```cyna
fn reduce_add<T, const N: usize>(value: vector<T, N>): T
```

Adds all lanes in a pairwise tree and returns the result as one lane.
Integer overflow traps at any step. Floating-point lanes round pairwise.

##### `reduce_add_wrapping`

```cyna
fn reduce_add_wrapping<T, const N: usize>(value: vector<T, N>): T
```

Adds integer lanes in a pairwise tree, wrapping at the lane width.

##### `reduce_and`

```cyna
fn reduce_and<T, const N: usize>(value: vector<T, N>): T
```

Combines every integer lane with bitwise AND.

##### `reduce_or`

```cyna
fn reduce_or<T, const N: usize>(value: vector<T, N>): T
```

Combines every integer lane with bitwise OR.

##### `reduce_xor`

```cyna
fn reduce_xor<T, const N: usize>(value: vector<T, N>): T
```

Combines every integer lane with bitwise XOR.

##### `reduce_min`

```cyna
fn reduce_min<T, const N: usize>(value: vector<T, N>): T
```

Returns the smallest numeric lane.
For floating-point lanes, any NaN produces NaN, and opposite signed
zeros return `-0.0`.

##### `reduce_max`

```cyna
fn reduce_max<T, const N: usize>(value: vector<T, N>): T
```

Returns the largest numeric lane.
For floating-point lanes, any NaN produces NaN, and opposite signed
zeros return `0.0`.

##### `splat`

```cyna
fn splat<T, const N: usize>(value: T): vector<T, N>
```

Repeats `value` in every lane.
Supply `N` as an explicit generic argument or through an expected vector
type. A nested `splat` also inherits `N` from sibling vector arguments in
the enclosing call.

##### `tail_mask`

```cyna
fn tail_mask<const N: usize>(remaining: usize): mask<N>
```

Returns a mask whose first `remaining` lanes are enabled, saturating at `N`.
A count of zero disables every lane; a count of `N` or more enables every
lane. Supply `N` as an explicit generic argument or through an expected
`mask<N>` type.

##### `masked_load`

```cyna
fn masked_load<T, const N: usize>(items: []const T, index: usize, mask: mask<N>, fallback: vector<T, N>): vector<T, N>
```

Loads enabled lanes from `items` at `index + lane` and uses `fallback` for
disabled lanes. The starting index may equal the slice length when every
lane is disabled. Traps before the access if `index` is greater than the
slice length or any enabled lane is out of bounds.

##### `masked_store`

```cyna
fn masked_store<T, const N: usize>(items: []T, index: usize, mask: mask<N>, value: vector<T, N>): void
```

Stores each enabled lane at `index + lane` and leaves disabled positions
unchanged. Uses the same base-index and enabled-lane bounds checks as
`masked_load`.

##### `load`

```cyna
fn load<T, const N: usize>(items: []const T, index: usize): vector<T, N>
```

Loads `N` contiguous lanes from `items` starting at `index`.
Traps if fewer than `N` elements remain. Supply `N` as an explicit generic
argument or through an expected vector type.

##### `store`

```cyna
fn store<T, const N: usize>(items: []T, index: usize, value: vector<T, N>): void
```

Stores `N` contiguous lanes into `items` starting at `index`.
Traps if fewer than `N` elements remain. Supply `N` as an explicit generic
argument or through `value`'s vector type.

##### `select`

```cyna
fn select<T, const N: usize>(condition: mask<N>, yes: vector<T, N>, no: vector<T, N>): vector<T, N>
```

Selects each lane from `yes` when the corresponding condition lane is true,
and from `no` otherwise.

##### `from_array`

```cyna
fn from_array<T, const N: usize>(items: [N]T): vector<T, N>
```

Copies a fixed-size numeric array into a vector with the same element type
and lane count.

##### `to_array`

```cyna
fn to_array<T, const N: usize>(value: vector<T, N>): [N]T
```

Copies each numeric lane into an array in lane order.

## `std.binary`

Endian-aware integer encoding and decoding for byte sequences.

### Types

#### `BinaryError`

```cyna
pub enum BinaryError: i32
```

- `truncated = 0`

#### `BinaryInteger`

```cyna
pub union BinaryInteger = u16 | u32;
```

### Functions

##### `from_be`

```cyna
fn from_be<T: BinaryInteger>(bytes: []const u8): T ! BinaryError
```

##### `from_le`

```cyna
fn from_le<T: BinaryInteger>(bytes: []const u8): T ! BinaryError
```

##### `to_be`

```cyna
fn to_be<T: BinaryInteger, const N: usize>(value: T): [N]u8 ! BinaryError
```

##### `to_le`

```cyna
fn to_le<T: BinaryInteger, const N: usize>(value: T): [N]u8 ! BinaryError
```

## `std.io`

Readers, writers, and process standard streams.

### Types

#### `WriterWriteFn`

```cyna
type WriterWriteFn = c fn(*c_char, c_llong, ?*c_void): c_llong;
```

#### `ReaderReadFn`

```cyna
type ReaderReadFn = c fn(*c_char, c_llong, ?*c_void): c_llong;
```

#### `Stdin`

```cyna
pub struct Stdin
```

#### `Stdout`

```cyna
pub struct Stdout
```

#### `Stderr`

```cyna
pub struct Stderr
```

#### `BufferedReader`

```cyna
pub struct BufferedReader<R: Reader>
```

**Methods**

##### `BufferedReader.fill_buffer`

```cyna
fn fill_buffer(self: &BufferedReader<R>): []const u8 ! IoError
```

##### `BufferedReader.discard`

```cyna
fn discard(self: &BufferedReader<R>, count: usize): usize
```

##### `BufferedReader.buffered`

```cyna
fn buffered(self: &const BufferedReader<R>): usize
```

##### `BufferedReader.capacity`

```cyna
fn capacity(self: &const BufferedReader<R>): usize
```

##### `BufferedReader.into_inner`

```cyna
fn into_inner(self: BufferedReader<R>): R ! IoError
```

#### `BufferedWriter`

```cyna
pub struct BufferedWriter<W: Writer & Flushable>
```

**Methods**

##### `BufferedWriter.close`

```cyna
fn close(self: BufferedWriter<W>): void ! IoError
```

##### `BufferedWriter.buffered`

```cyna
fn buffered(self: &const BufferedWriter<W>): usize
```

##### `BufferedWriter.capacity`

```cyna
fn capacity(self: &const BufferedWriter<W>): usize
```

##### `BufferedWriter.into_inner`

```cyna
fn into_inner(self: BufferedWriter<W>): W ! IoError
```

#### `IoError`

```cyna
pub enum IoError: i32
```

- `read_failed = 0`
- `write_failed`
- `limit_exceeded`
- `invalid_count`
- `no_progress`
- `unavailable`
- `invalid_buffer_size`
- `unexpected_eof`
- `buffered_data`

#### `Reader`

```cyna
pub protocol Reader
```

##### `Reader.read`

```cyna
fn read(self: &Self, dest: []u8): usize ! IoError
```


#### `Writer`

```cyna
pub protocol Writer
```

##### `Writer.write`

```cyna
fn write(self: &Self, data: []const u8): usize ! IoError
```


#### `Flushable`

```cyna
pub protocol Flushable
```

##### `Flushable.flush`

```cyna
fn flush(self: &Self): void ! IoError
```


### Functions

##### `install_stdout_writer`

```cyna
fn install_stdout_writer(write_fn: WriterWriteFn, ctx: ?*c_void): void
```

##### `clear_stdout_writer`

```cyna
fn clear_stdout_writer(): void
```

##### `install_stderr_writer`

```cyna
fn install_stderr_writer(write_fn: WriterWriteFn, ctx: ?*c_void): void
```

##### `clear_stderr_writer`

```cyna
fn clear_stderr_writer(): void
```

##### `install_stdin_reader`

```cyna
fn install_stdin_reader(read_fn: ReaderReadFn, ctx: ?*c_void): void
```

##### `clear_stdin_reader`

```cyna
fn clear_stdin_reader(): void
```

##### `write_string`

```cyna
fn write_string(value: string): void
```

##### `write_line`

```cyna
fn write_line(value: string): void
```

##### `stdin`

```cyna
fn stdin(): Stdin
```

##### `stdout`

```cyna
fn stdout(): Stdout
```

##### `stderr`

```cyna
fn stderr(): Stderr
```

##### `buffered_reader`

```cyna
fn buffered_reader<R: Reader>(reader: R): BufferedReader<R>
```

##### `buffered_reader_with_capacity`

```cyna
fn buffered_reader_with_capacity<R: Reader>(reader: R, capacity: usize): BufferedReader<R> ! IoError
```

##### `buffered_writer`

```cyna
fn buffered_writer<W: Writer & Flushable>(writer: W): BufferedWriter<W>
```

##### `buffered_writer_with_capacity`

```cyna
fn buffered_writer_with_capacity<W: Writer & Flushable>(writer: W, capacity: usize): BufferedWriter<W> ! IoError
```

##### `read_to_end`

```cyna
fn read_to_end<R: Reader>(reader: &R, max_bytes: usize): List<u8> ! IoError
```

##### `read_exact`

```cyna
fn read_exact<R: Reader>(reader: &R, dest: []u8): void ! IoError
```

##### `write_all`

```cyna
fn write_all<W: Writer>(writer: &W, data: []const u8): void ! IoError
```

## `std.fmt`

Formatting helpers for writing values into byte buffers.

### Types

#### `FormatSpec`

```cyna
pub struct FormatSpec
```

**Fields**

- `pub width: usize`
- `pub alignment: ?Alignment`
- `pub style: Style`

#### `FormatError`

```cyna
pub enum FormatError: i32
```

- `buffer_too_small = 0`

#### `Alignment`

```cyna
pub enum Alignment
```

- `left = 0`
- `right`
- `center`

#### `Style`

```cyna
pub enum Style
```

- `decimal = 0`
- `lower_hex`
- `upper_hex`
- `binary`
- `octal`

#### `Formattable`

```cyna
pub union Formattable = ByteSlice | bool | u64 | i64 | string;
```

### Functions

##### `format`

```cyna
fn format<T: Formattable>(dest: []u8, value: T, spec: ?FormatSpec): usize ! FormatError
```

Writes a value into `dest`. An interpolated string uses the same format
grammar as `print` and is written directly into `dest` without creating an
intermediate `string`. Returns the number of bytes written.

## `std.parse`

Generic text parsing through the `FromString` protocol.

### Functions

##### `parse`

```cyna
fn parse<T: FromString>(text: string): T ! Error
```

## `std.json`

JSON parsing, validation, and encoding.

### Types

#### `Number`

```cyna
pub struct Number
```

**Fields**

- `pub spelling: string`

**Methods**

##### `Number.text`

```cyna
fn text(self: &const Number): string
```

##### `Number.is_integer`

```cyna
fn is_integer(self: &const Number): bool
```

#### `Member`

```cyna
pub struct Member
```

**Fields**

- `pub key: string`
- `pub value: Value`

#### `Object`

```cyna
pub struct Object
```

**Fields**

- `pub members: List<Member>`

**Methods**

##### `Object.len`

```cyna
fn len(self: &const Object): usize
```

##### `Object.find_index`

```cyna
fn find_index(self: &const Object, key: string): ?usize
```

##### `Object.contains`

```cyna
fn contains(self: &const Object, key: string): bool
```

##### `Object.has`

```cyna
fn has(self: &const Object, key: string): bool
```

##### `Object.bool`

```cyna
fn bool(self: &const Object, key: string): ?bool
```

##### `Object.int`

```cyna
fn int(self: &const Object, key: string): ?i64
```

##### `Object.i64`

```cyna
fn i64(self: &const Object, key: string): ?i64
```

##### `Object.float`

```cyna
fn float(self: &const Object, key: string): ?f64
```

##### `Object.string`

```cyna
fn string(self: &const Object, key: string): ?string
```

##### `Object.index`

```cyna
fn index(self: &const Object, key: string): &const Value
```

#### `Array`

```cyna
pub struct Array
```

**Fields**

- `pub items: List<Value>`

**Methods**

##### `Array.len`

```cyna
fn len(self: &const Array): usize
```

##### `Array.bool`

```cyna
fn bool(self: &const Array, index: usize): ?bool
```

##### `Array.int`

```cyna
fn int(self: &const Array, index: usize): ?i64
```

##### `Array.i64`

```cyna
fn i64(self: &const Array, index: usize): ?i64
```

##### `Array.float`

```cyna
fn float(self: &const Array, index: usize): ?f64
```

##### `Array.string`

```cyna
fn string(self: &const Array, index: usize): ?string
```

##### `Array.index`

```cyna
fn index(self: &const Array, index: usize): &const Value
```

#### `Error`

```cyna
pub enum Error: i32
```

- `unexpected_end = 0`
- `invalid_token`
- `invalid_escape`
- `invalid_unicode`
- `trailing_data`
- `duplicate_key`
- `depth_exceeded`
- `invalid_utf8`

#### `Value`

```cyna
pub union Value
```

- `null`
- `bool: bool`
- `number: Number`
- `string: string`
- `array: Array`
- `object: Object`

#### `JSONText`

```cyna
pub union JSONText = string | []u8 | []const u8;
```

### Functions

##### `parse`

```cyna
fn parse<T: JSONText>(text: T): Value ! Error
```

##### `validate`

```cyna
fn validate<T: JSONText>(text: T): void ! Error
```

##### `stringify`

```cyna
fn stringify(value: &const Value, pretty: bool): string
```

## `std.encoding`

UTF-8 validation and hexadecimal encoding helpers.

### Types

#### `HexError`

```cyna
pub enum HexError
```

- `odd_length = 0`
- `invalid_digit`

### Functions

##### `utf8_first_error`

```cyna
fn utf8_first_error(bytes: []const u8): ?Utf8Issue
```

##### `encode_hex`

```cyna
fn encode_hex(bytes: []const u8): string
```

##### `decode_hex`

```cyna
fn decode_hex(text: string): List<u8> ! HexError
```

## `std.crypto`

SHA-256 and HMAC-SHA-256 helpers.

### Functions

##### `sha256`

```cyna
fn sha256(data: []const u8): [32]u8
```

##### `hmac_sha256`

```cyna
fn hmac_sha256(key: []const u8, data: []const u8): [32]u8
```

##### `verify_hmac_sha256`

```cyna
fn verify_hmac_sha256(key: []const u8, data: []const u8, tag: []const u8): bool
```

## `std.fs`

Files, directories, metadata, and filesystem traversal.

### Types

#### `Metadata`

```cyna
pub struct Metadata
```

**Fields**

- `pub kind: FileKind`
- `pub size: ?u64`
- `pub modified_ns: ?i64`
- `pub permissions: Permissions`

#### `DirEntry`

```cyna
pub struct DirEntry
```

**Fields**

- `pub name: string`
- `pub kind: FileKind`

#### `WalkEntry`

```cyna
pub struct WalkEntry
```

**Fields**

- `pub path: string`
- `pub kind: FileKind`
- `pub depth: usize`

#### `File`

```cyna
pub c struct File
```

**Methods**

##### `File.close`

```cyna
fn close(self: File): void ! FsError
```

##### `File.metadata`

```cyna
fn metadata(self: &File): Metadata ! FsError
```

#### `Walker`

```cyna
pub struct Walker
```

**Methods**

##### `Walker.next`

```cyna
fn next(self: &Walker): ?WalkEntry ! FsError
```

#### `FsError`

```cyna
pub enum FsError: i32
```

- `not_found = 0`
- `permission_denied`
- `already_exists`
- `invalid_path`
- `io_error`
- `invalid_mode`
- `invalid_utf8`
- `cross_device`
- `unsupported`
- `is_directory`
- `not_regular_file`
- `not_directory`
- `too_many_symlinks`

#### `FileKind`

```cyna
pub enum FileKind: i32
```

- `file = 0`
- `dir`
- `symlink`
- `other`

#### `UnixMode`

```cyna
pub flags UnixMode: u32
```

- `owner_read = 256`
- `owner_write = 128`
- `owner_execute = 64`
- `group_read = 32`
- `group_write = 16`
- `group_execute = 8`
- `other_read = 4`
- `other_write = 2`
- `other_execute = 1`
- `setuid = 2048`
- `setgid = 1024`
- `sticky = 512`

#### `CopyIfExists`

```cyna
pub enum CopyIfExists
```

- `error`
- `replace`

#### `OpenMode`

```cyna
pub flags OpenMode: u8
```

- `read = 1`
- `write = 2`
- `create = 4`
- `truncate = 8`
- `append = 16`
- `create_new = 32`

#### `Permissions`

```cyna
pub union Permissions
```

- `unix: UnixMode`
- `windows: bool`

#### `FileReadData`

```cyna
pub union FileReadData = string | [:]u8;
```

#### `FileWriteData`

```cyna
pub union FileWriteData = string | []const u8 | []u8;
```

### Functions

##### `unix_mode_from_bits`

```cyna
fn unix_mode_from_bits(bits: u32): UnixMode ! FsError
```

##### `unix_mode_bits`

```cyna
fn unix_mode_bits(mode: UnixMode): u32
```

##### `canonicalize`

```cyna
fn canonicalize(path: string): string ! FsError
```

##### `read`

```cyna
fn read<T: FileReadData>(path: string): T ! FsError
```

##### `metadata`

```cyna
fn metadata(path: string, follow_symlinks: bool): Metadata ! FsError
```

##### `set_permissions`

```cyna
fn set_permissions(path: string, permissions: Permissions): void ! FsError
```

##### `exists`

```cyna
fn exists(path: string): bool ! FsError
```

##### `open`

```cyna
fn open(path: string, mode: OpenMode): File ! FsError
```

##### `open_read`

```cyna
fn open_read(path: string): File ! FsError
```

##### `open_write`

```cyna
fn open_write(path: string): File ! FsError
```

##### `make_dir`

```cyna
fn make_dir(path: string, recursive: bool): void ! FsError
```

##### `remove_dir`

```cyna
fn remove_dir(path: string, recursive: bool): void ! FsError
```

##### `remove`

```cyna
fn remove(path: string): void ! FsError
```

##### `copy`

```cyna
fn copy(from: string, to: string, if_exists: CopyIfExists): u64 ! FsError
```

##### `rename`

```cyna
fn rename(from: string, to: string): void ! FsError
```

##### `walk`

```cyna
fn walk(root: string): Walker ! FsError
```

##### `write`

```cyna
fn write<T: FileWriteData>(path: string, data: T): void ! FsError
```

##### `list_dir`

```cyna
fn list_dir(path: string): List<DirEntry> ! FsError
```

## `std.path`

Host path string manipulation.

### Types

#### `PathError`

```cyna
pub enum PathError: i32
```

- `incompatible_roots = 0`
- `unsupported_path`

### Functions

##### `join`

```cyna
fn join(parts: []const string): string
```

##### `basename`

```cyna
fn basename(path: string): string
```

##### `dirname`

```cyna
fn dirname(path: string): string
```

##### `extension`

```cyna
fn extension(path: string): ?string
```

##### `stem`

```cyna
fn stem(path: string): string
```

##### `is_absolute`

```cyna
fn is_absolute(path: string): bool
```

##### `normalize`

```cyna
fn normalize(path: string): string
```

##### `relative`

```cyna
fn relative(base: string, target: string): string ! PathError
```

## `std.time`

Wall-clock, monotonic time, and duration helpers.

### Types

#### `Duration`

```cyna
pub struct Duration
```

**Methods**

##### `Duration.zero`

```cyna
fn zero(): Duration
```

##### `Duration.nanoseconds`

```cyna
fn nanoseconds(value: i64): Duration
```

##### `Duration.microseconds`

```cyna
fn microseconds(value: i64): Duration ! TimeError
```

##### `Duration.milliseconds`

```cyna
fn milliseconds(value: i64): Duration ! TimeError
```

##### `Duration.seconds`

```cyna
fn seconds(value: i64): Duration ! TimeError
```

##### `Duration.minutes`

```cyna
fn minutes(value: i64): Duration ! TimeError
```

##### `Duration.hours`

```cyna
fn hours(value: i64): Duration ! TimeError
```

##### `Duration.total_nanoseconds`

```cyna
fn total_nanoseconds(self: &const Duration): i64
```

##### `Duration.total_microseconds`

```cyna
fn total_microseconds(self: &const Duration): i64
```

##### `Duration.total_milliseconds`

```cyna
fn total_milliseconds(self: &const Duration): i64
```

##### `Duration.total_seconds`

```cyna
fn total_seconds(self: &const Duration): i64
```

##### `Duration.total_minutes`

```cyna
fn total_minutes(self: &const Duration): i64
```

##### `Duration.total_hours`

```cyna
fn total_hours(self: &const Duration): i64
```

##### `Duration.plus`

```cyna
fn plus(self: &const Duration, other: Duration): Duration ! TimeError
```

##### `Duration.minus`

```cyna
fn minus(self: &const Duration, other: Duration): Duration ! TimeError
```

##### `Duration.negated`

```cyna
fn negated(self: &const Duration): Duration ! TimeError
```

#### `Instant`

```cyna
pub struct Instant
```

**Methods**

##### `Instant.now`

```cyna
fn now(): Instant ! TimeError
```

##### `Instant.elapsed`

```cyna
fn elapsed(self: &const Instant): Duration ! TimeError
```

##### `Instant.duration_since`

```cyna
fn duration_since(self: &const Instant, other: Instant): Duration ! TimeError
```

##### `Instant.plus`

```cyna
fn plus(self: &const Instant, duration: Duration): Instant ! TimeError
```

##### `Instant.minus`

```cyna
fn minus(self: &const Instant, duration: Duration): Instant ! TimeError
```

#### `WallTime`

```cyna
pub c struct WallTime
```

**Methods**

##### `WallTime.now`

```cyna
fn now(): WallTime ! TimeError
```

##### `WallTime.unix`

```cyna
fn unix(seconds: i64, nanoseconds: u32): WallTime ! TimeError
```

##### `WallTime.unix_seconds`

```cyna
fn unix_seconds(self: &const WallTime): i64
```

##### `WallTime.unix_nanoseconds`

```cyna
fn unix_nanoseconds(self: &const WallTime): u32
```

##### `WallTime.duration_since`

```cyna
fn duration_since(self: &const WallTime, other: WallTime): Duration ! TimeError
```

##### `WallTime.plus`

```cyna
fn plus(self: &const WallTime, duration: Duration): WallTime ! TimeError
```

##### `WallTime.minus`

```cyna
fn minus(self: &const WallTime, duration: Duration): WallTime ! TimeError
```

#### `TimeError`

```cyna
pub enum TimeError: i32
```

- `unavailable = 0`
- `overflow`
- `invalid_duration`
- `invalid_time`

### Functions

##### `sleep`

```cyna
fn sleep(duration: Duration): void ! TimeError
```

##### `sleep_until`

```cyna
fn sleep_until(deadline: Instant): void ! TimeError
```

##### `monotonic_ns`

```cyna
fn monotonic_ns(): i64 ! TimeError
```

### Globals

#### `UNIX_EPOCH`

```cyna
pub const UNIX_EPOCH: WallTime
```

## `std.math`

Hosted scalar math functions for f16, bf16, f32, and f64 values.
f16 and bf16 operations promote through f32 and round back to their format.

### Types

#### `FloatValue`

```cyna
pub union FloatValue = f16 | bf16 | f32 | f64;
```

### Functions

##### `log2`

```cyna
fn log2<T: FloatValue>(value: T): T
```

##### `log`

```cyna
fn log<T: FloatValue>(value: T): T
```

##### `exp`

```cyna
fn exp<T: FloatValue>(value: T): T
```

##### `sqrt`

```cyna
fn sqrt<T: FloatValue>(value: T): T
```

##### `pow`

```cyna
fn pow<T: FloatValue>(base: T, exponent: T): T
```

##### `round`

```cyna
fn round<T: FloatValue>(value: T): T
```

##### `exp2`

```cyna
fn exp2<T: FloatValue>(value: T): T
```

##### `floor`

```cyna
fn floor<T: FloatValue>(value: T): T
```

##### `f64_to_f32_rounded`

```cyna
fn f64_to_f32_rounded(value: f64): ?f32
```

##### `f64_to_f16_rounded`

```cyna
fn f64_to_f16_rounded(value: f64): ?f16
```

##### `f64_to_bf16_rounded`

```cyna
fn f64_to_bf16_rounded(value: f64): ?bf16
```

##### `f16_to_f32`

```cyna
fn f16_to_f32(value: f16): f32
```

##### `bf16_to_f32`

```cyna
fn bf16_to_f32(value: bf16): f32
```

##### `f32_to_f64`

```cyna
fn f32_to_f64(value: f32): f64
```

##### `fma`

```cyna
fn fma<T: FloatValue>(first: T, second: T, addend: T): T
```

##### `sigmoid`

```cyna
fn sigmoid<T: FloatValue>(value: T): T
```

##### `silu`

```cyna
fn silu<T: FloatValue>(value: T): T
```

##### `gelu`

```cyna
fn gelu<T: FloatValue>(value: T): T
```

##### `tanh`

```cyna
fn tanh<T: FloatValue>(value: T): T
```

##### `erf`

```cyna
fn erf<T: FloatValue>(value: T): T
```

##### `sin`

```cyna
fn sin<T: FloatValue>(value: T): T
```

##### `cos`

```cyna
fn cos<T: FloatValue>(value: T): T
```

## `std.process`

Processes, environment variables, command arguments, and pipes.

### Types

#### `EnvPair`

```cyna
pub struct EnvPair
```

**Fields**

- `pub key: string`
- `pub value: string`

#### `ExitStatus`

```cyna
pub struct ExitStatus
```

**Fields**

- `pub code: ?i32`
- `pub success: bool`

#### `Output`

```cyna
pub struct Output
```

**Fields**

- `pub status: ExitStatus`
- `pub stdout: [:]u8`
- `pub stderr: [:]u8`

**Methods**

##### `Output.stdout_text`

```cyna
fn stdout_text(self: &const Output): string ! ProcessError
```

##### `Output.stderr_text`

```cyna
fn stderr_text(self: &const Output): string ! ProcessError
```

#### `CommandBuilder`

```cyna
pub struct CommandBuilder
```

**Fields**

- `pub program: string`
- `pub argv: List<string>`
- `pub cwd_path: ?string`
- `pub env_pairs: List<EnvPair>`
- `pub clear_env_flag: bool`
- `pub stdin_mode: Stdio`
- `pub stdout_mode: Stdio`
- `pub stderr_mode: Stdio`
- `pub stdin_configured: bool`
- `pub stdout_configured: bool`
- `pub stderr_configured: bool`

**Methods**

##### `CommandBuilder.arg`

```cyna
fn arg(self: CommandBuilder, value: string): CommandBuilder
```

##### `CommandBuilder.args`

```cyna
fn args(self: CommandBuilder, values: []const string): CommandBuilder
```

##### `CommandBuilder.cwd`

```cyna
fn cwd(self: CommandBuilder, path: string): CommandBuilder
```

##### `CommandBuilder.env`

```cyna
fn env(self: CommandBuilder, key: string, value: string): CommandBuilder
```

##### `CommandBuilder.clear_env`

```cyna
fn clear_env(self: CommandBuilder): CommandBuilder
```

##### `CommandBuilder.stdin`

```cyna
fn stdin(self: CommandBuilder, mode: Stdio): CommandBuilder
```

##### `CommandBuilder.stdout`

```cyna
fn stdout(self: CommandBuilder, mode: Stdio): CommandBuilder
```

##### `CommandBuilder.stderr`

```cyna
fn stderr(self: CommandBuilder, mode: Stdio): CommandBuilder
```

##### `CommandBuilder.run`

```cyna
fn run(self: CommandBuilder, input: ?[]const u8): ExitStatus ! ProcessError
```

##### `CommandBuilder.run_with_output`

```cyna
fn run_with_output(self: CommandBuilder, input: ?[]const u8, max_output_bytes: ?usize): Output ! ProcessError
```

##### `CommandBuilder.spawn`

```cyna
fn spawn(self: CommandBuilder): Process ! ProcessError
```

#### `ProcessStdin`

```cyna
pub struct ProcessStdin
```

**Methods**

##### `ProcessStdin.close`

```cyna
fn close(self: ProcessStdin): void ! ProcessError
```

#### `ProcessStdout`

```cyna
pub struct ProcessStdout
```

**Methods**

##### `ProcessStdout.close`

```cyna
fn close(self: ProcessStdout): void ! ProcessError
```

#### `ProcessStderr`

```cyna
pub struct ProcessStderr
```

**Methods**

##### `ProcessStderr.close`

```cyna
fn close(self: ProcessStderr): void ! ProcessError
```

#### `Process`

```cyna
pub struct Process
```

**Methods**

##### `Process.stdin`

```cyna
fn stdin(self: &Process): ProcessStdin ! ProcessError
```

##### `Process.stdout`

```cyna
fn stdout(self: &Process): ProcessStdout ! ProcessError
```

##### `Process.stderr`

```cyna
fn stderr(self: &Process): ProcessStderr ! ProcessError
```

##### `Process.wait`

```cyna
fn wait(self: Process): ExitStatus ! ProcessError
```

##### `Process.kill`

```cyna
fn kill(self: &Process): void ! ProcessError
```

##### `Process.try_wait`

```cyna
fn try_wait(self: &Process): ?ExitStatus ! ProcessError
```

#### `ProcessError`

```cyna
pub enum ProcessError: i32
```

- `not_found = 0`
- `permission_denied`
- `invalid_argument`
- `invalid_utf8`
- `io_error`
- `spawn_failed`
- `wait_failed`
- `pipe_not_configured`
- `pipe_already_taken`
- `output_limit_exceeded`

#### `Stdio`

```cyna
pub enum Stdio: i32
```

- `inherit = 0`
- `null`
- `piped`

### Functions

##### `getenv`

```cyna
fn getenv(key: string): ?string
```

Reads one variable from the current process environment.

##### `setenv`

```cyna
fn setenv(key: string, value: string): void ! ProcessError
```

Sets one process environment variable.

##### `unsetenv`

```cyna
fn unsetenv(key: string): void ! ProcessError
```

Removes one process environment variable.

##### `clear_environment`

```cyna
fn clear_environment(): void ! ProcessError
```

Removes every variable from the current process environment.

##### `environment`

```cyna
fn environment(): List<EnvPair> ! ProcessError
```

Returns an owned snapshot of the current process environment.

##### `cwd`

```cyna
fn cwd(): string ! ProcessError
```

##### `exe_path`

```cyna
fn exe_path(): string ! ProcessError
```

##### `pid`

```cyna
fn pid(): u32 ! ProcessError
```

##### `parent_pid`

```cyna
fn parent_pid(): ?u32 ! ProcessError
```

##### `stdin_is_tty`

```cyna
fn stdin_is_tty(): bool ! ProcessError
```

##### `stdout_is_tty`

```cyna
fn stdout_is_tty(): bool ! ProcessError
```

##### `stderr_is_tty`

```cyna
fn stderr_is_tty(): bool ! ProcessError
```

##### `exit`

```cyna
fn exit(code: i32): void
```

##### `args`

```cyna
fn args(): []const string
```

##### `command`

```cyna
fn command(program: string): CommandBuilder
```

## `std.config`

Typed process-wide configuration stored directly in schema settings.

### Types

#### `Setting`

```cyna
pub struct Setting<T: ConfigValue>
```

**Fields**

- `pub key: string`
- `pub env_name: string`
- `pub default_value: T`
- `pub invalid_fallback: ?T`
- `pub value: ?T`
  Runtime-owned committed value. Do not assign this field directly.
- `pub value_generation: u64`
  Runtime-owned generation for `value`. Do not assign this field directly.
- `pub pending: ?T`
  Runtime-owned staged value. Do not assign this field directly.
- `pub pending_generation: u64`
  Runtime-owned generation for `pending`. Do not assign this field directly.

**Methods**

##### `Setting.get`

```cyna
fn get(self: &const Setting<T>): T
```

##### `Setting.set`

```cyna
fn set(self: &Setting<T>, value: T): void
```

#### `Schema`

```cyna
pub struct Schema
```

**Methods**

##### `Schema.add`

```cyna
fn add<T: ConfigValue>(self: &const Schema, setting: &Setting<T>): void ! ConfigError
```

#### `ConfigError`

```cyna
pub enum ConfigError: i32
```

- `invalid_value = 0`
- `environment`
- `duplicate_setting`

#### `ConfigValue`

```cyna
pub union ConfigValue = bool | i8 | i16 | i32 | i64 | isize | u8 | u16 | u32 | u64 | usize | f32 | f64 | string;
```

### Functions

##### `load`

```cyna
fn load(describe: fn(&const Schema): void ! ConfigError): void ! ConfigError
```

##### `refresh`

```cyna
fn refresh(describe: fn(&const Schema): void ! ConfigError): void ! ConfigError
```

##### `get`

```cyna
fn get(key: string): ?string
```

##### `parse_positive_usize`

```cyna
fn parse_positive_usize(raw: string): usize ! ConfigError
```

##### `parse_non_empty_string`

```cyna
fn parse_non_empty_string(raw: string): string ! ConfigError
```

## `std.telemetry`

Metrics, spans, and telemetry export hooks.

### Types

#### `Metric`

```cyna
pub struct Metric
```

**Fields**

- `pub group: string`
- `pub name: string`
- `pub kind: MetricKind`
- `pub unit: MetricUnit`

#### `Attribute`

```cyna
pub struct Attribute
```

**Fields**

- `pub key: string`
- `pub kind: AttributeKind`
- `pub boolean: bool`
- `pub integer: i64`
- `pub float: f64`
- `pub text: string`

#### `TraceContext`

```cyna
pub struct TraceContext
```

**Fields**

- `pub trace_id: u64`
- `pub span_id: u64`
- `pub sampled: bool`

#### `SpanHandle`

```cyna
pub struct SpanHandle
```

**Fields**

- `pub id: usize`
- `pub context: TraceContext`

#### `Backend`

```cyna
pub struct Backend
```

**Fields**

- `pub context: usize`
- `pub metric_add: fn(usize, Metric, i64): void`
- `pub metric_set: fn(usize, Metric, i64): void`
- `pub span_start: fn(usize, TraceContext, i64, string, SpanKind, []const Attribute): SpanHandle`
- `pub span_event: fn(usize, usize, i64, string, []const Attribute): void`
- `pub span_end: fn(usize, usize, i64, SpanStatus): void`
- `pub enabled: bool`

**Methods**

##### `Backend.add`

```cyna
fn add(self: Backend, metric: Metric, delta: i64): void
```

##### `Backend.set`

```cyna
fn set(self: Backend, metric: Metric, value: i64): void
```

##### `Backend.start_span`

```cyna
fn start_span(self: Backend, parent: TraceContext, name: string, kind: SpanKind, attributes: []const Attribute): Scope
```

#### `Scope`

```cyna
pub struct Scope
```

**Fields**

- `pub backend: Backend`
- `pub handle: SpanHandle`

**Methods**

##### `Scope.event`

```cyna
fn event(self: Scope, name: string, attributes: []const Attribute): void
```

##### `Scope.child`

```cyna
fn child(self: Scope, name: string, kind: SpanKind, attributes: []const Attribute): Scope
```

##### `Scope.end`

```cyna
fn end(self: Scope, status: SpanStatus): void
```

#### `MetricKind`

```cyna
pub enum MetricKind: i32
```

- `counter = 0`
- `gauge`

#### `MetricUnit`

```cyna
pub enum MetricUnit: i32
```

- `count = 0`
- `bytes`
- `nanoseconds`

#### `SpanKind`

```cyna
pub enum SpanKind: i32
```

- `internal = 0`
- `server`
- `client`
- `producer`
- `consumer`

#### `SpanStatus`

```cyna
pub enum SpanStatus: i32
```

- `unset = 0`
- `ok`
- `err`

#### `AttributeKind`

```cyna
pub enum AttributeKind: i32
```

- `boolean = 0`
- `integer`
- `float`
- `text`

### Functions

##### `bool_attribute`

```cyna
fn bool_attribute(key: string, value: bool): Attribute
```

##### `int_attribute`

```cyna
fn int_attribute(key: string, value: i64): Attribute
```

##### `float_attribute`

```cyna
fn float_attribute(key: string, value: f64): Attribute
```

##### `text_attribute`

```cyna
fn text_attribute(key: string, value: string): Attribute
```

##### `root_context`

```cyna
fn root_context(): TraceContext
```

##### `disabled`

```cyna
fn disabled(): Backend
```

## `std.thread`

Threads, handles, and task groups.

### Types

#### `TaskHandle`

```cyna
pub c struct TaskHandle
```

#### `TaskJoinRaw`

```cyna
pub c struct TaskJoinRaw
```

#### `Task`

```cyna
pub struct Task<R>
```

**Methods**

##### `Task.cancel`

```cyna
fn cancel(self: &const Task<R>): TaskStatus
```

##### `Task.join`

```cyna
fn join(self: Task<R>): R ! TaskStatus
```

##### `Task.try_join`

```cyna
fn try_join(self: &Task<R>): ?R ! TaskStatus
```

##### `Task.discard`

```cyna
fn discard(self: Task<R>): TaskStatus
```

#### `TaskGroup`

```cyna
pub c struct TaskGroup
```

**Methods**

##### `TaskGroup.spawn`

```cyna
fn spawn<T, R>(self: &const TaskGroup, entry: fn(T): R, input: T): Task<R> ! TaskStatus
```

##### `TaskGroup.spawn_context`

```cyna
fn spawn_context<T, R>(self: &const TaskGroup, entry: fn(&TaskContext, T): R, input: T): Task<R> ! TaskStatus
```

##### `TaskGroup.init`

```cyna
fn init(capacity: u32): TaskGroup ! TaskGroupError
```

##### `TaskGroup.finish`

```cyna
fn finish(self: TaskGroup): void
```

##### `TaskGroup.cancel_and_wait`

```cyna
fn cancel_and_wait(self: TaskGroup): void
```

#### `ThreadId`

```cyna
pub c struct ThreadId
```

**Methods**

##### `ThreadId.is_valid`

```cyna
fn is_valid(self: ThreadId): bool
```

##### `ThreadId.equals`

```cyna
fn equals(self: ThreadId, other: ThreadId): bool
```

#### `Thread`

```cyna
pub c struct Thread
```

**Methods**

##### `Thread.id`

```cyna
fn id(self: &const Thread): ThreadId
```

##### `Thread.join`

```cyna
fn join(self: Thread): ThreadOutcome
```

##### `Thread.detach`

```cyna
fn detach(self: Thread): ThreadOutcome
```

#### `ThreadFailure`

```cyna
pub c struct ThreadFailure
```

**Fields**

- `pub code: ThreadError`
- `pub handle: Thread`

#### `ThreadOpRaw`

```cyna
pub c struct ThreadOpRaw
```

#### `TaskSpawnRaw`

```cyna
pub c struct TaskSpawnRaw
```

#### `TaskContext`

```cyna
pub c struct TaskContext
```

**Methods**

##### `TaskContext.spawn`

```cyna
fn spawn<T, R>(self: &const TaskContext, entry: fn(&TaskContext, T): R, input: T): Task<R> ! TaskStatus
```

##### `TaskContext.is_cancelled`

```cyna
fn is_cancelled(self: &const TaskContext): bool
```

#### `ThreadError`

```cyna
pub enum ThreadError: i32
```

- `unsupported = 0`
- `spawn_failed`
- `join_failed`
- `detach_failed`

#### `TaskGroupError`

```cyna
pub enum TaskGroupError: i32
```

- `invalid_capacity = 0`
- `no_memory`

#### `TaskStatus`

```cyna
pub enum TaskStatus: i32
```

- `ok = 0`
- `invalid`
- `closed`
- `no_memory`
- `thread_failed`
- `pending`
- `cancelled`
- `consumed`

#### `ThreadOutcome`

```cyna
pub union ThreadOutcome
```

- `settled`
- `retry: ThreadFailure`

### Functions

##### `try_join_void`

```cyna
fn try_join_void(task: &Task<void>): TaskStatus
```

##### `current_id`

```cyna
fn current_id(): ThreadId
```

##### `spawn`

```cyna
fn spawn<T>(entry: fn(T): void, value: T): Thread ! ThreadError
```

## `std.sync`

Locks, atomic values, and synchronization primitives.

### Types

#### `Mutex`

```cyna
pub c struct Mutex
```

**Methods**

##### `Mutex.init`

```cyna
fn init(): Mutex
```

##### `Mutex.is_valid`

```cyna
fn is_valid(self: Mutex): bool
```

##### `Mutex.lock`

```cyna
fn lock(self: Mutex): SyncStatus
```

##### `Mutex.try_lock`

```cyna
fn try_lock(self: Mutex): SyncStatus
```

##### `Mutex.unlock`

```cyna
fn unlock(self: Mutex): SyncStatus
```

##### `Mutex.destroy`

```cyna
fn destroy(self: Mutex): SyncStatus
```

#### `Condvar`

```cyna
pub c struct Condvar
```

**Methods**

##### `Condvar.init`

```cyna
fn init(): Condvar
```

##### `Condvar.is_valid`

```cyna
fn is_valid(self: Condvar): bool
```

##### `Condvar.wait`

```cyna
fn wait(self: Condvar, mutex: Mutex): SyncStatus
```

##### `Condvar.signal`

```cyna
fn signal(self: Condvar): SyncStatus
```

##### `Condvar.broadcast`

```cyna
fn broadcast(self: Condvar): SyncStatus
```

##### `Condvar.destroy`

```cyna
fn destroy(self: Condvar): SyncStatus
```

#### `SharedHandle`

```cyna
pub c struct SharedHandle
```

#### `Shared`

```cyna
pub struct Shared<T>
```

**Methods**

##### `Shared.from_ptr`

```cyna
fn from_ptr(ptr: *T): Shared<T>
```

##### `Shared.from_leaked`

```cyna
fn from_leaked(value: ^T): Shared<T>
```

##### `Shared.is_valid`

```cyna
fn is_valid(self: Shared<T>): bool
```

##### `Shared.lock`

```cyna
fn lock(self: Shared<T>): SyncStatus
```

##### `Shared.unlock`

```cyna
fn unlock(self: Shared<T>): SyncStatus
```

##### `Shared.with`

```cyna
fn with<U>(self: Shared<T>, context: U, action: fn(&T, U): void): SyncStatus
```

Locks the value, runs `action`, then unlocks it before returning.
Do not call methods on this `Shared` from `action`; the lock is not reentrant.

##### `Shared.with_result`

```cyna
fn with_result<U, R>(self: Shared<T>, context: U, action: fn(&T, U): R): R ! SyncStatus
```

Locks the value, returns the result of `action`, then unlocks it.
Do not call methods on this `Shared` from `action`; the lock is not reentrant.

##### `Shared.destroy`

```cyna
fn destroy(self: Shared<T>): SyncStatus
```

#### `Locked`

```cyna
pub struct Locked<T>
```

**Methods**

##### `Locked.init`

```cyna
fn init(value: T): Locked<T>
```

##### `Locked.is_valid`

```cyna
fn is_valid(self: Locked<T>): bool
```

##### `Locked.with`

```cyna
fn with<U>(self: Locked<T>, context: U, action: fn(&T, U): void): SyncStatus
```

Locks the value, runs `action`, then unlocks it before returning.
Do not call methods on this `Locked` from `action`; the lock is not reentrant.

##### `Locked.with_result`

```cyna
fn with_result<U, R>(self: Locked<T>, context: U, action: fn(&T, U): R): R ! SyncStatus
```

Locks the value, returns the result of `action`, then unlocks it.
Do not call methods on this `Locked` from `action`; the lock is not reentrant.

##### `Locked.destroy`

```cyna
fn destroy(self: Locked<T>): SyncStatus
```

#### `ConcurrentList`

```cyna
pub struct ConcurrentList<T>
```

Each method call takes its own lock. Batch related reads or writes in one
`with` or `with_result` callback. Do not call methods on this wrapper from
the callback; the lock is not reentrant.

**Methods**

##### `ConcurrentList.init`

```cyna
fn init(): ConcurrentList<T>
```

##### `ConcurrentList.is_valid`

```cyna
fn is_valid(self: ConcurrentList<T>): bool
```

##### `ConcurrentList.len`

```cyna
fn len(self: ConcurrentList<T>): usize ! SyncStatus
```

##### `ConcurrentList.clear`

```cyna
fn clear(self: ConcurrentList<T>): SyncStatus
```

##### `ConcurrentList.push`

```cyna
fn push(self: ConcurrentList<T>, value: T): SyncStatus
```

##### `ConcurrentList.push_len`

```cyna
fn push_len(self: ConcurrentList<T>, value: T): usize ! SyncStatus
```

##### `ConcurrentList.with_index`

```cyna
fn with_index<U>(self: ConcurrentList<T>, index: usize, context: U, action: fn(&T, U): void): SyncStatus
```

##### `ConcurrentList.with_index_result`

```cyna
fn with_index_result<U, R>(self: ConcurrentList<T>, index: usize, context: U, action: fn(&T, U): R): R ! SyncStatus
```

##### `ConcurrentList.with`

```cyna
fn with<U>(self: ConcurrentList<T>, context: U, action: fn(&List<T>, U): void): SyncStatus
```

Runs `action` while holding the lock for the whole callback.
Do not call methods on this wrapper from `action`.

##### `ConcurrentList.with_result`

```cyna
fn with_result<U, R>(self: ConcurrentList<T>, context: U, action: fn(&List<T>, U): R): R ! SyncStatus
```

Runs `action` while holding the lock and returns its result.
Do not call methods on this wrapper from `action`.

##### `ConcurrentList.destroy`

```cyna
fn destroy(self: ConcurrentList<T>): SyncStatus
```

#### `ConcurrentSlotMap`

```cyna
pub struct ConcurrentSlotMap<T>
```

Each method call takes its own lock. Batch related reads or writes in one
`with` or `with_result` callback. Do not call methods on this wrapper from
the callback; the lock is not reentrant.

**Methods**

##### `ConcurrentSlotMap.init`

```cyna
fn init(): ConcurrentSlotMap<T>
```

##### `ConcurrentSlotMap.is_valid`

```cyna
fn is_valid(self: ConcurrentSlotMap<T>): bool
```

##### `ConcurrentSlotMap.len`

```cyna
fn len(self: ConcurrentSlotMap<T>): usize ! SyncStatus
```

##### `ConcurrentSlotMap.contains`

```cyna
fn contains(self: ConcurrentSlotMap<T>, key: SlotMapKey): bool ! SyncStatus
```

##### `ConcurrentSlotMap.insert`

```cyna
fn insert(self: ConcurrentSlotMap<T>, value: T): SlotMapKey ! SyncStatus
```

##### `ConcurrentSlotMap.with`

```cyna
fn with<U>(self: ConcurrentSlotMap<T>, context: U, action: fn(&SlotMap<T>, U): void): SyncStatus
```

Runs `action` while holding the lock for the whole callback.
Do not call methods on this wrapper from `action`.

##### `ConcurrentSlotMap.with_result`

```cyna
fn with_result<U, R>(self: ConcurrentSlotMap<T>, context: U, action: fn(&SlotMap<T>, U): R): R ! SyncStatus
```

Runs `action` while holding the lock and returns its result.
Do not call methods on this wrapper from `action`.

##### `ConcurrentSlotMap.destroy`

```cyna
fn destroy(self: ConcurrentSlotMap<T>): SyncStatus
```

#### `AtomicI32`

```cyna
pub c struct AtomicI32
```

**Methods**

##### `AtomicI32.init`

```cyna
fn init(value: i32): AtomicI32
```

##### `AtomicI32.is_valid`

```cyna
fn is_valid(self: AtomicI32): bool
```

##### `AtomicI32.destroy`

```cyna
fn destroy(self: AtomicI32): SyncStatus
```

##### `AtomicI32.load`

```cyna
fn load(self: AtomicI32, order: MemoryOrder): i32
```

##### `AtomicI32.store`

```cyna
fn store(self: AtomicI32, value: i32, order: MemoryOrder): SyncStatus
```

##### `AtomicI32.exchange`

```cyna
fn exchange(self: AtomicI32, value: i32, order: MemoryOrder): i32
```

##### `AtomicI32.fetch_add`

```cyna
fn fetch_add(self: AtomicI32, value: i32, order: MemoryOrder): i32
```

##### `AtomicI32.compare_exchange`

```cyna
fn compare_exchange(self: AtomicI32, expected: i32, desired: i32, success: MemoryOrder, failure: MemoryOrder): bool
```

#### `AtomicUsize`

```cyna
pub c struct AtomicUsize
```

**Methods**

##### `AtomicUsize.init`

```cyna
fn init(value: usize): AtomicUsize
```

##### `AtomicUsize.is_valid`

```cyna
fn is_valid(self: AtomicUsize): bool
```

##### `AtomicUsize.destroy`

```cyna
fn destroy(self: AtomicUsize): SyncStatus
```

##### `AtomicUsize.load`

```cyna
fn load(self: AtomicUsize, order: MemoryOrder): usize
```

##### `AtomicUsize.store`

```cyna
fn store(self: AtomicUsize, value: usize, order: MemoryOrder): SyncStatus
```

##### `AtomicUsize.exchange`

```cyna
fn exchange(self: AtomicUsize, value: usize, order: MemoryOrder): usize
```

##### `AtomicUsize.fetch_add`

```cyna
fn fetch_add(self: AtomicUsize, value: usize, order: MemoryOrder): usize
```

##### `AtomicUsize.compare_exchange`

```cyna
fn compare_exchange(self: AtomicUsize, expected: usize, desired: usize, success: MemoryOrder, failure: MemoryOrder): bool
```

#### `AtomicBool`

```cyna
pub c struct AtomicBool
```

**Methods**

##### `AtomicBool.init`

```cyna
fn init(value: bool): AtomicBool
```

##### `AtomicBool.is_valid`

```cyna
fn is_valid(self: AtomicBool): bool
```

##### `AtomicBool.destroy`

```cyna
fn destroy(self: AtomicBool): SyncStatus
```

##### `AtomicBool.load`

```cyna
fn load(self: AtomicBool, order: MemoryOrder): bool
```

##### `AtomicBool.store`

```cyna
fn store(self: AtomicBool, value: bool, order: MemoryOrder): SyncStatus
```

##### `AtomicBool.exchange`

```cyna
fn exchange(self: AtomicBool, value: bool, order: MemoryOrder): bool
```

##### `AtomicBool.compare_exchange`

```cyna
fn compare_exchange(self: AtomicBool, expected: bool, desired: bool, success: MemoryOrder, failure: MemoryOrder): bool
```

#### `SyncStatus`

```cyna
pub enum SyncStatus: i32
```

- `ok = 0`
- `invalid_handle`
- `lock_failed`
- `unlock_failed`
- `destroy_failed`
- `busy`
- `wait_failed`
- `signal_failed`
- `broadcast_failed`

#### `MemoryOrder`

```cyna
pub enum MemoryOrder: i32
```

- `relaxed = 0`
- `acquire`
- `release`
- `acq_rel`
- `seq_cst`

### Functions

##### `shared`

```cyna
fn shared<T>(value: T): Shared<T>
```

##### `locked`

```cyna
fn locked<T>(value: T): Locked<T>
```

##### `concurrent_list`

```cyna
fn concurrent_list<T>(): ConcurrentList<T>
```

##### `concurrent_slot_map`

```cyna
fn concurrent_slot_map<T>(): ConcurrentSlotMap<T>
```

##### `is_valid`

```cyna
fn is_valid(mutex: Mutex): bool
```

##### `atomic_i32_is_valid`

```cyna
fn atomic_i32_is_valid(cell: AtomicI32): bool
```

##### `atomic_usize_is_valid`

```cyna
fn atomic_usize_is_valid(cell: AtomicUsize): bool
```

##### `atomic_bool_is_valid`

```cyna
fn atomic_bool_is_valid(cell: AtomicBool): bool
```

## `std.own`

Shared ownership helpers backed by reference-counted handles.

### Types

#### `ArcHandle`

```cyna
pub c struct ArcHandle
```

#### `Arc`

```cyna
pub struct Arc<T>
```

**Methods**

##### `Arc.init`

```cyna
fn init(value: T): Arc<T>
```

##### `Arc.is_valid`

```cyna
fn is_valid(self: Arc<T>): bool
```

##### `Arc.with`

```cyna
fn with<U>(self: Arc<T>, context: U, action: fn(&T, U): void): SyncStatus
```

##### `Arc.with_result`

```cyna
fn with_result<U, R>(self: Arc<T>, context: U, action: fn(&T, U): R): R ! SyncStatus
```

##### `Arc.raw`

```cyna
fn raw(self: &const Arc<T>): c_ulong
```

##### `Arc.from_raw`

```cyna
fn from_raw(raw: c_ulong): Arc<T>
```

##### `Arc.borrow`

```cyna
fn borrow(self: &const Arc<T>): &const T
```

### Functions

##### `arc`

```cyna
fn arc<T>(value: T): Arc<T>
```

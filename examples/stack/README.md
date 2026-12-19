# Checking shared storage across MoonBit libraries

Run the examples from this directory. The workspace uses the local StrideLens checkout and downloads the other modules from Mooncakes.

```sh
moon update
moon test .
moon test . --target js
```

[adapters.mbt](adapters.mbt) converts three descriptor types to `View`. The core library has no dependency on these packages.

## Four records in 32 bytes

[records_wbtest.mbt](records_wbtest.mbt) wraps one byte array in a MoonGGML tensor and a MoonVec buffer. The test writes a flag through MoonVec and reads it back through the tensor's host image. It then tries two proposed placements of a two-byte field using a MoonTile layout.

| Field | Source | Start | Stride | Width | Access |
| --- | --- | ---: | ---: | ---: | --- |
| reading | MoonGGML I32 slice | 0 | 8 | 4 | Read |
| flag | MoonVec U8 view | 4 | 8 | 1 | Read |
| new_field | MoonTile mode | 3 or 5 | 8 | 2 | Write |

At offset 3 the first write would touch the last byte of the reading and the flag. At 5 it fits in the three spare bytes of each record. The test uses `inspect_buffer` to check both placements before any write to the new field.

## Conversions

| Package | What the adapter uses | Test case |
| --- | --- | --- |
| [MoonVec 0.2.3](https://github.com/moonbitstack/moonvec/blob/3c7ce95b5531f4f87c52b614a672c74f56cbddb1/src/ndarray.mbt#L71-L134) | Shape, element strides, element offset and dtype size. Widen to Int64 before converting to bytes. | Alternate elements, a reversed slice and a zero-stride broadcast. |
| [MoonTile 0.1.1](https://github.com/moonbitstack/moontile/blob/e339c1937f8e352c9994f22cfb6ad4c27a01018f/src/layout/layout.mbt#L84-L133) | Flatten affine modes in layout order. Set `unit_bytes` for one offset unit and `width` for the actual bytes per access. | Offsets 0, 3, 6, 9 are distinct. Four-byte accesses in byte units overlap at 3. With four-byte units they are disjoint. |
| [MoonGGML 0.1.2](https://github.com/moonbitstack/moonggml/blob/523539cfb053f1eb7d2b7a3c742dde7841ac70b7/src/tensor/tensor.mbt#L188-L209) | `ne()` supplies the dimensions, `nb()` the byte strides. For contiguous packed tensors, axis zero counts blocks. | Even and odd F32 slices, a shifted even slice and a 64 × 2 Q4_0 tensor occupying 72 bytes. |

Use one byte origin for all views. For example, a sliced tensor may contain 16 bytes of data spread across a 32-byte allocation. Use the underlying storage size as the capacity. The test constructs a shared array explicitly. Conversions that materialize a copy create another allocation.

## Which check to use

- MoonVec exposes [offset iteration](https://github.com/moonbitstack/moonvec/blob/3c7ce95b5531f4f87c52b614a672c74f56cbddb1/src/pkg.generated.mbti#L139) for walking an array. StrideLens can compare views from their descriptors before walking the data.
- MoonTile checks [distinct offsets and memory banks](https://github.com/moonbitstack/moontile/blob/e339c1937f8e352c9994f22cfb6ad4c27a01018f/src/layout/smt.mbt#L44-L96). Its [simulator](https://github.com/moonbitstack/moontile/blob/e339c1937f8e352c9994f22cfb6ad4c27a01018f/src/sim/sim.mbt#L30-L124) tracks thread accesses. Use that simulator for barrier and race questions. The adapter accepts affine layouts. A swizzled cube requires its own address mapping.
- MoonGGML checks [shared storage identity](https://github.com/moonbitstack/moonggml/blob/523539cfb053f1eb7d2b7a3c742dde7841ac70b7/src/tensor/tensor.mbt#L237-L244) and [arena slot lifetimes](https://github.com/moonbitstack/moonggml/blob/523539cfb053f1eb7d2b7a3c742dde7841ac70b7/src/plan/plan.mbt#L103-L135). StrideLens answers which coordinates in those views touch a common byte. The adapter rejects noncontiguous quantized tensors.

The suite runs [six adapter tests](adapters_wbtest.mbt) and the [shared record case](records_wbtest.mbt).

## Dependencies

The examples call the public APIs of [MoonVec](https://github.com/moonbitstack/moonvec), [MoonTile](https://github.com/moonbitstack/moontile), [MoonGGML](https://github.com/moonbitstack/moonggml) and [MoonVar](https://github.com/moonbitstack/moonvar). All four use Apache-2.0. MoonVar supplies the mutable byte slice in the shared record test. The adapters and tests are part of StrideLens under [MIT](../../LICENSE).

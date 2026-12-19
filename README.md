# StrideLens

**Byte-level diagnostics for strided views in pure MoonBit.** Check a buffer boundary, find two indices sharing storage, or compare views of different element widths. Only the descriptors are needed.

StrideLens 用形状、字节步长、起点和元素宽度检查内存布局。它不分配张量，不访问缓冲区，也不依赖特定硬件。比如两个元素分别占用字节 16–19 和 19–20。它们的起点不同，仍然共用字节 19。

## Run from source

Install the [MoonBit toolchain](https://www.moonbitlang.com/download/). This checkout uses only the standard library. The default target is Wasm GC. The JavaScript target additionally needs Node.js.

```sh
git clone https://github.com/haqimi666/stridelens.git
cd stridelens
moon check --deny-warn
moon build
moon test
moon run cmd/main -- 32 '4:8:0:4' '::19:2'
```

The first argument is the buffer capacity in bytes. Pass one or two descriptors of the form `shape:strides:offset:width`. Separate axes with commas. A scalar has two empty lists, as in `::19:2`. All numbers are decimal signed 64-bit integers. Dimensions and capacity must be nonnegative, width positive. Coordinates are zero-based. All displacements and widths are in **bytes**.

## 可复现示例

| 命令参数（放在 `moon run cmd/main --` 后面） | 怎么看结果 | 可采取的操作 |
| --- | --- | --- |
| `8 '3:-3:5:2'` | 反向取样时，第 2 号元素占用区间 `[-1,1)`，左端越界 | 把起点改成 6，三次访问就都在容量内 |
| `12 '2,3:0,4:0:4'` | 广播使两行的第一个元素都访问字节 0 | 只读广播可以共用。若要独立写入，可改用行步长 12 和容量 24 |
| `32 '4:8:0:4' '::19:2'` | 两个视图各自都在容量内，第二个视图与第一个视图的第 2 号元素共用字节 19 | 将第二个视图起点改为 20，复查间隙能否容纳两个字节 |

In the third case the first view touches four ranges, `[0,4)`, `[8,12)`, `[16,20)` and `[24,28)`. The scalar occupies `[19,21)`. The `between` field is

```json
{"status":"overlap","left":["2"],"right":[],"byte":"19"}
```

Moving the scalar to `[20,22)` changes the result to `disjoint` even though the two outer spans still intersect. All integers are JSON strings to preserve precision. A valid report exits with code 0, even when it finds an issue. Invalid input gives an error object and exit code 2.

## Reading a report

- `span` is the smallest half-open interval covering a view. It may contain unused bytes. An empty view has a null span.
- `out_of_bounds` is null when every element fits. Otherwise it gives one index and the entire interval of that element.
- `internal` compares distinct coordinates in a single view. `between` compares two views in the **same address space**. Both report one witness for `overlap`, a proof of separation for `disjoint`, or `unknown` when the search budget runs out. Treat `unknown` as unresolved.
- Bounds and aliasing are independent checks. A view can be disjoint from itself at distinct coordinates and still extend outside its buffer. Overlap by itself says nothing about access order or whether writes are intended.

## Library and verification

Read the [executable MoonBit guide](guide.mbt.md) and [public interface](pkg.generated.mbti). StrideLens uses exact integer arithmetic for address calculations. The command line runs the library with its default search limit.

```sh
moon test --release
moon test --target js
moon test --release --target js
```

The [independent test oracle](oracle_test.mbt) enumerates individual bytes for 676 small layouts and 18,225 ordered pairs. It checks returned coordinates as well as decisions. [Row tests](rows_test.mbt) cover another 4,032 ordered pairs and check that one block visit suffices. Continuous integration runs both targets and replays the command-line cases above.

## 图像裁剪与不同的行间距

两块裁剪区域各有 20,000 行，每行保留 32 个 4 字节像素。第一块从字节 0 开始，行间距为 65,536 字节。第二块从字节 32,768 开始。只调整第二块的行间距，就会改变两者是否相交。

```sh
moon run cmd/main -- 2200000000 '20000,32:65536,4:0:4' '20000,32:65537,4:32768:4'
moon run cmd/main -- 2200000000 '20000,32:65536,4:0:4' '20000,32:65540,4:32768:4'
```

| 第二块的行间距 | `between` | 手工核验 |
| --- | --- | --- |
| 65,537 | `disjoint` | 每行多走 1 字节。到最后一行累计偏移仍不足以碰到下一行的像素 |
| 65,540 | `overlap` | `8162 × 65536` 与 `32768 + 8161 × 65540 + 31 × 4` 都等于 534904832 |

旧版 `f1c1425` 在默认搜索上限下对两组都返回 `unknown`。现在按[行区间计算](guide.mbt.md#comparing-two-cropped-images)，这两组在一次块访问内就能得到结论。这里的行间距是构造的测试参数，程序只处理元数据。

## Compare with real arrays

The optional [Python example](examples/check_numpy_views.py) takes seven pairs of slices of a single NumPy allocation, sends only their relative descriptors to the command line, checks the result against [`numpy.shares_memory`](https://numpy.org/doc/stable/reference/generated/numpy.shares_memory.html) and replays both coordinates for every hit. Run with Python 3.10+ and NumPy installed.

```sh
python examples/check_numpy_views.py
python examples/check_numpy_views.py --target js
```

[NumPy](https://github.com/numpy/numpy) ([BSD-3-Clause license](https://github.com/numpy/numpy/blob/main/LICENSE.txt)) is an external comparison in this example only. No NumPy code is included or required by the MoonBit library.

The implementation and fixtures were developed for this library. [MIT license](LICENSE).

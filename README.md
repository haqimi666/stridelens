# StrideLens

StrideLens 检查切片是否越界、两个视图是否占用同一字节，以及一组读写操作能否共用缓冲区。输入是形状、步长、起点和元素宽度。遇到重叠，程序会返回两边的坐标和一个共同字节。

[MoonBit API](https://github.com/haqimi666/stridelens/blob/main/pkg.generated.mbti) · [Library guide](https://github.com/haqimi666/stridelens/blob/main/guide.mbt.md) · [MoonVec、MoonTile 和 MoonGGML 示例](https://github.com/haqimi666/stridelens/tree/main/examples/stack)

## 找出两个视图共用的字节

在 MoonBit 模块目录中安装 StrideLens。也可以新建一个空目录，先在 `moon.mod` 里写一行 `name = "demo/example"`。

```sh
moon add haqimi666/stridelens@0.1.0
```

在 `moon.mod` 同一目录下建两个文件。

`moon.pkg`

```text
import {
  "haqimi666/stridelens",
}

pkgtype(kind: "executable")
```

`main.mbt`

```mbt
fn main {
  let a = @stridelens.parse_view("4:8:0:4").unwrap()
  let b = @stridelens.parse_view("::19:2").unwrap()
  match @stridelens.overlap(a, b) {
    Overlap(w) => println(w.byte)
    Disjoint => println("disjoint")
    Unknown => println("unknown")
  }
}
```

运行 `moon run .`，输出 `19`。把第二个视图的起点从 19 改成 20，输出就变成 `disjoint`。

## 用命令行查看重叠位置

安装 [MoonBit](https://www.moonbitlang.com/download/)，在终端运行以下命令。核心库只用标准库，默认目标为 Wasm GC。

```sh
git clone https://github.com/haqimi666/stridelens.git
cd stridelens
moon test
moon run cmd/main -- 32 '4:8:0:4' '::19:2'
```

第一块视图有 4 个元素，每隔 8 字节放一个，每个占 4 字节。第二块是一个从字节 19 开始、宽 2 字节的标量。

```text
字节     16 17 18 19 20 21 22 23
A[2]      x  x  x  x
B                  x  x
```

输出中的 `between` 给出了两个坐标。`[]` 表示标量。

```json
{"status":"overlap","left":["2"],"right":[],"byte":"19"}
```

当 B 从字节 20 开始时，它占用字节 20 和 21，正好落在 A 的两个元素之间。

## 参数和结果

第一个参数是缓冲区容量。后面跟一到两个 `形状:步长:起点:元素宽度`。各轴用逗号分隔，坐标从 0 开始。步长、起点、宽度和容量都以字节为单位。

| 输入参数 | 检查结果 |
| --- | --- |
| `8 '3:-3:5:2'` | 反向切片的元素起点为 5、2、−1。坐标 [2] 访问区间 [−1, 1)，左端越界 |
| `12 '2,3:0,4:0:4'` | 广播视图的 [0, 0] 和 [1, 0] 都访问字节 0 |
| `24 '2,3:12,4:0:4'` | 行步长改为 12，两行可独立写入 |

- `span` 给出最小覆盖区间，含左端、不含右端。区间内可以有空隙。空视图的结果为 `null`。
- `out_of_bounds` 给出一个越界坐标和该元素的区间。全部在容量内时为 `null`。
- `internal` 比较同一视图内的不同坐标，`between` 比较两个视图。结果为 `overlap`、`disjoint` 或 `unknown`。最后一种表示搜索预算用尽，仍无法判定。

输入使用十进制有符号 64 位整数。维度和容量非负，元素宽度为正。地址和元素总数用任意精度整数计算，JSON 以字符串保留精度。输出有效报告时退出码为 0，参数错误时为 2。

## 同时检查多个读写区域

一条 8 字节记录里，读数占字节 0 到 3，标记占字节 4。还要写入一个 2 字节字段，放在哪里合适？

```sh
moon run cmd/main -- --check 32 'r:reading:4:8:0:4' 'r:flag:4:8:4:1' 'w:new_field:4:8:3:2'
moon run cmd/main -- --check 32 'r:reading:4:8:0:4' 'r:flag:4:8:4:1' 'w:new_field:4:8:5:2'
```

第一条在字节 3 和 4 分别碰到读数和标记，结果为 `conflict`。第二条把新字段移到字节 5 和 6，结果为 `clear`。

`--check` 在每个视图前加上 `读写模式:名称:`。名称要唯一，不能为空或包含冒号。`r` 表示读，`w` 表示写，`rw` 表示读写。每次检查同一缓冲区、同一阶段内需要独立访问的视图，所有偏移相对于同一个起点。

多个读者可以共享字节。只要一方写入，检查就会报告重叠。写入视图还会检查内部重叠。存在越界或冲突时返回 `conflict`，未发现冲突但有检查未完成时返回 `inconclusive`，全部通过时返回 `clear`。具体限制见[读写检查](https://github.com/haqimi666/stridelens/blob/main/guide.mbt.md#checking-an-unordered-phase)。

## 图像裁剪

两块裁剪区域各有 20,000 行，每行保留 32 个 4 字节像素。第一块从字节 0 开始，行间距为 65,536 字节。第二块从字节 32,768 开始。

```sh
moon run cmd/main -- 2200000000 '20000,32:65536,4:0:4' '20000,32:65537,4:32768:4'
moon run cmd/main -- 2200000000 '20000,32:65536,4:0:4' '20000,32:65540,4:32768:4'
```

第二块的行间距为 65,537 时，两块分离。改成 65,540 后，A 的 [8162, 0] 和 B 的 [8161, 31] 从同一个字节开始。

```text
8162 × 65536 = 32768 + 8161 × 65540 + 31 × 4 = 534904832
```

两例都能在一次块访问内判定。[行区间算法](https://github.com/haqimi666/stridelens/blob/main/guide.mbt.md#comparing-two-cropped-images)直接用步长和行宽计算。

## 测试与示例

```sh
moon check --deny-warn
moon build
moon test --release
moon test --target js
```

JavaScript 目标需要 Node.js。[逐字节测试](https://github.com/haqimi666/stridelens/blob/main/oracle_test.mbt)核对 676 个小布局和 18,225 对视图。[行布局测试](https://github.com/haqimi666/stridelens/blob/main/rows_test.mbt)另核对 4,032 对视图。[读写测试](https://github.com/haqimi666/stridelens/blob/main/access_oracle_test.mbt)枚举三个视图的布局与读写模式，共 5,832 组。

- 在源码目录进入 `examples/stack`，运行 `moon test .`。示例会从 Mooncakes 获取依赖，实际调用 MoonVec、MoonTile 和 MoonGGML。
- 安装 Python 3.10+ 和 [NumPy](https://github.com/numpy/numpy) 后，在仓库根目录运行 `python examples/check_numpy_views.py`。脚本比较七组数组切片和 [numpy.shares_memory](https://numpy.org/doc/stable/reference/generated/numpy.shares_memory.html) 的结果，并按坐标复核重叠字节。NumPy 使用 [BSD-3-Clause](https://github.com/numpy/numpy/blob/main/LICENSE.txt) 许可证。

[MIT License](https://github.com/haqimi666/stridelens/blob/main/LICENSE)

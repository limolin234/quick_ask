# qs

一个轻量的终端问答工具：输入英文单词时查询有道词典，输入其他问题时调用 DeepSeek，并将回答直接输出到终端。

## 特性

- 英文单词查询音标、释义和例句
- 支持包含连字符或撇号的英文词组
- 通过管道或输入重定向，把命令输出或文件内容交给 DeepSeek 分析
- 其他问题通过 DeepSeek 流式输出中文回答
- 单文件、零第三方 Python 依赖

## 环境要求

- Python 3.8 或更高版本
- 查询英文单词：可以访问有道词典接口
- 询问普通问题：需要 DeepSeek API Key

## 安装

```bash
git clone https://github.com/limolin234/quick_ask.git
cd quick_ask
chmod +x qs
```

也可以不安装，直接使用：

```bash
python3 qs --help
```

## 配置 DeepSeek

询问普通问题或分析管道内容需要配置 API Key。建议通过环境变量设置，不要把密钥写进代码或提交到仓库：

```bash
export DEEPSEEK_API_KEY="你的 API Key"
```

默认请求地址和模型来自脚本中的配置，也可以通过环境变量覆盖：

```bash
export DEEPSEEK_API_URL="https://api.deepseek.com/chat/completions"
export DEEPSEEK_MODEL="deepseek-v4-flash"
```

## 使用

查询单词：

```bash
./qs hello
./qs well-known
./qs hello world
```

询问问题：

```bash
./qs 解释一下 TCP 和 UDP 的区别
```

结合命令输出或文件内容提问：

```bash
ls -l | ./qs 这些都是什么
git diff | ./qs summarize
./qs 找出报错原因 < build.log
```

收到非空文本后，`qs` 会用中括号包住这段文本并标明“管道内容”，再附上你的问题，一起发给 DeepSeek。即使问题是纯英文，也会直接调用 DeepSeek。省略问题时（如 `ls -l | ./qs`），默认请模型解释管道内容。

查看帮助：

```bash
./qs --help
```

没有管道输入或输入仅含空白时，程序按原有规则处理命令行参数。全部参数符合英文单词格式时优先查询有道，其他输入以及有道返回结果无法确认复合词时会使用 DeepSeek。

## 学术英文翻译 en

同目录下的 en 将全部输入翻译为学术风格英文；已有英文则进行学术润色。仅输出译文，保留原意、术语、数值、公式和引用，不回答原文中的问题。

沿用 qs 的 DEEPSEEK_API_KEY、DEEPSEEK_API_URL 和 DEEPSEEK_MODEL 配置，支持流式输出。

    ./en 本文提出了一种低功耗微环谐振器稳定方法。
    ./en < abstract.txt
    cat abstract.txt | ./en
    ./en --help

如需直接使用 en 命令，将脚本放入 PATH 中的目录。输入文本会发送至配置的 DeepSeek 接口。

## 数据与隐私

本工具会把英文单词查询发送到有道接口，并把普通问题及管道或重定向读入的文本发送到 `DEEPSEEK_API_URL` 指定的接口。请先检查命令输出和文件中是否含有密钥等敏感信息，并遵守相关服务的使用条款和隐私政策。项目本身不保存查询记录。

## 许可证

本项目采用 [MIT License](LICENSE)。

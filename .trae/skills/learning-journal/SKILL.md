---
name: "learning-journal"
description: "记录 DeFi 学习过程，以个人日记风格记录每日实践。Invoke when user wants to document daily learning or generate learning journal articles."
---

# 学习日记 Skill

将每日学习过程以个人日记风格记录成 HTML 文章。

## 写作风格

- 第一人称，从个人角度出发
- 语言自然，避免 AI 味
- 包含实践过程、疑问、解答、总结
- 适当保留命令输出片段

## 输出规范

- 放在 `docs/` 目录
- 文件名按序号：`1.html`, `2.html`...
- HTML 格式，便于直接复制发布
- 预留图片位置用 `<!-- 图片: 描述 -->` 注释

## 文章结构

```html
<h1>标题</h1>

<h2>背景</h2>
<p>今天想做什么，为什么</p>

<h2>遇到的问题</h2>
<p>问题描述 + 报错信息</p>

<h2>解决过程</h2>
<p>逐步记录探索过程</p>

<h2>关键知识点</h2>
<p>从实践中总结的概念</p>

<h2>下一步</h2>
<p>明天计划做什么</p>
```

## 调用方式

用户提供当日学习内容后，生成对应的 HTML 文件。
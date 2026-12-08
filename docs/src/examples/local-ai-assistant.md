---
title: "Local AI assistant: private RAG over your own documents"
description: A practical walkthrough of running a local LLM on PAI with retrieval over a personal document collection — no cloud, no telemetry, no data leaving the stick.
---

# Local AI assistant: private RAG over your own documents

By the end of this guide you will have a local assistant that can
answer questions about your own papers, notes, and PDFs without any
of that material leaving the PAI stick. The weights, the index, the
queries, and the answers all stay on-device.

Complete [getting-started.md](getting-started.md) first — you need Ollama and
persistence already working.

Before committing to this workflow for anything important, read
[Hardware requirements](../usage/hardware.md) to calibrate expectations
about speed, and [Choosing a model](../ai/choosing-a-model.md) for what
local models will and will not do well.

---

## What you'll build

- A local embedding model for turning documents into vectors
- A local chat model for answering questions
- A vector index over a directory of your files
- A small CLI that asks questions and shows which documents the answer
  came from

**Time:** ~1 hour, plus embedding time (depends on corpus size).
**Disk:** Allow 10–20 GB in persistence for models and index.

---

## Step 1 - Pull the two models you need

You need one model for embeddings (small, fast) and one for chat
(larger, slower). Embedding and chat are different jobs — one model
for both is almost never the right choice.

```sh
ollama pull nomic-embed-text
ollama pull llama3.1:8b-instruct-q4_K_M
```

Adjust the chat model to your hardware. On 8 GB RAM, use a 3B-class
model. On a workstation with a discrete GPU, step up to 13B or larger.
Check [Hardware requirements](../usage/hardware.md) and
[Choosing a model](../ai/choosing-a-model.md) before committing.

---

## Step 2 - Organize your corpus inside persistence

Everything the assistant will read lives in one directory under
persistence so it survives reboots and nothing leaks to tmpfs.

```sh
mkdir -p ~/persist/rag/{docs,index,cache}
ln -sfn ~/persist/rag ~/rag
```

Put your PDFs, markdown, and text files under `~/rag/docs/`. A few
hundred documents is a reasonable starting size; a few thousand will
work but the initial embedding pass is long.

If you're curating research, mirror the directory structure you
already use elsewhere. Flat directories become unsearchable once the
corpus grows.

---

## Step 3 - Check the RAG tooling

PAI ships [`pai-rag`](https://github.com/nirholas/pai/blob/main/shared/includes/usr/local/bin/pai-rag),
a small Python script that talks to two local services: Ollama at
`localhost:11434` and a Qdrant vector store at `localhost:6333`. Qdrant is
installed by the
[0683 hook](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0683-install-qdrant.hook.chroot)
and stores its data under `/var/lib/qdrant/storage`.

Check that everything is reachable:

```sh
pai-rag status
```

If Qdrant is not running, `pai-rag` tells you to start it:

```sh
systemctl --user start qdrant
```

Two environment variables select the models. Set them to the ones you
pulled in Step 2 before you index, because the embedding model used to
index must also be used to query:

```sh
export PAI_RAG_EMBED_MODEL="nomic-embed-text"
export PAI_RAG_CHAT_MODEL="llama3.1:8b-instruct-q4_K_M"
```

If you leave them unset, `pai-rag` defaults to `nomic-embed-text` for
embeddings and `llama3.2:8b` for answers.

---

## Step 4 - Build the index

This is the long step.

```sh
pai-rag index ~/rag/docs
```

The tool walks the directory, splits text-like files (Markdown, plain
text, source code, CSV, JSON, HTML and similar) into chunks of about
1200 characters, embeds each chunk with Ollama, and upserts the vectors
into a Qdrant collection named `pai`. It prints one line per file as it
goes. PDFs are not read directly: convert them to text first (for
example with `pdftotext`).

While it runs, check RAM usage with `htop`. If the machine is swapping
heavily, use a smaller embedding or chat model.

---

## Step 5 - Ask your first question

```sh
pai-rag query "What did the 2023 review say about retrieval failure modes?"
```

`pai-rag` embeds the question, retrieves the six closest chunks, and
streams an answer from the chat model. The prompt tells the model to
answer only from those chunks and to cite the source path for each claim.

Always check the cited sources, not just the answer. Local models
hallucinate. RAG reduces hallucination when the answer is in the
corpus; it does not eliminate it, and it does not help at all when
the corpus simply doesn't contain the answer.

---

## Step 6 - Update the index as your corpus grows

`pai-rag index` does not detect changes: every run upserts new points, so
running it twice over the same files stores their chunks twice. When you
add or change documents, rebuild the collection from scratch:

```sh
pai-rag reset
pai-rag index ~/rag/docs
```

`pai-rag status` shows how many vectors the collection holds.

If you change the embedding model, you must reset and rebuild. Old
vectors and new queries do not mix.

---

## Step 7 - Keep the assistant honest

Local RAG feels authoritative because it cites sources. That can mask
two failure modes:

- **Retrieval misses.** The right chunk exists but wasn't retrieved,
  so the model answers from prior knowledge instead. Look for
  answers where the cited chunks don't actually contain the claim.
- **Extraction errors.** PDF text extraction is lossy. Tables,
  formulas, and scanned pages often come through garbled. If an
  answer depends on a table, open the original.

A good habit: once a week, pick a question you already know the
answer to and ask the assistant. If it's wrong, tune.

---

## What you learned

- Why embedding and chat are separate model choices.
- How to organize a corpus so it survives reboots.
- How to build and rebuild a local vector index.
- Why sources matter more than the answer, and how local RAG can
  still be misleading.
- How to keep the system honest as the corpus grows.

---

## Next steps

- For travel with your index, see
  [travel-and-network-hardening.md](travel-and-network-hardening.md) —
  the corpus is often the most sensitive thing on the stick.
- For what local models will not do well, see
  [Choosing a model](../ai/choosing-a-model.md).
- For performance numbers by hardware class, see
  [Hardware requirements](../usage/hardware.md).
- For the ethics of building personal archives at scale, see
  [ETHICS.md](../ETHICS.md).

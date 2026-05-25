# LLM & ML Integration

Rules for AI/ML service integration in the project.

- **Native SDKs** (OpenAI, Anthropic, etc.) — for simple LLM calls
- **LangGraph, LangChain** — for complex AI workflows (TypeScript versions for Node.js)
- **Python** MAY be used for mature ML ecosystem needs. Python services go in `services/` with own `pyproject.toml` and Dockerfile
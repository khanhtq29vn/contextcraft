"""Exercise the installed wheel without repository imports or test dependencies."""

import json

from contextcraft import Config, Engine, Input, TokenCounter


def main() -> None:
    config = Config(output_format="json", budget_tokens=300)
    with Engine(config) as engine:
        with engine.analyze_inputs(
            [Input("hello.py", "def hello():\n    return '日本語'\n")]
        ) as analysis:
            artifact = engine.generate(analysis)
            assert analysis.metadata().files[0].language == "python"
    assert json.loads(artifact.content)["files"] == ["hello.py"]
    assert "日本語" in artifact.content
    with TokenCounter() as counter:
        assert artifact.tokens == counter.count(artifact.content) <= config.budget_tokens


if __name__ == "__main__":
    main()

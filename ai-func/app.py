import os
import random
from flask import Flask, request, jsonify
from google import genai
from google.genai import types
from google.genai.errors import APIError

app = Flask(__name__)

client = genai.Client(api_key=os.environ["API_KEY"])

# Ordered by fastest response speed and highest free-tier availability
FREE_TIER_MODELS = [
    "gemini-3.5-flash-lite",  # Fastest overall ("Fastest" tier), minimal default thinking
    #"gemini-4-hydrogen",      # Next-gen fast model ("Fast" tier)
    #"gemini-3.8-flash",       # Fast fallback
    "gemini-3.6-flash",       # General-availability Flash fallback
    "gemini-3-flash-preview", # Preview Flash fallback
]

SYSTEM_INSTRUCTION = (
    "You are a game backend. Generate a valid 20x20 2D array of integers representing a colorful top-down map that is an organic, sprawling town plaza with winding streets.\n"
    "- Return ONLY raw JSON (a 20x20 array of integers) with no markdown or extra text.\n"
    "- There MUST be AT LEAST ONE ROUTE between any two open areas.\n"
    "- 0: Walkable corridor / empty space.\n"
    "- 1 to 9: Solid walls representing mosaic/varied colored tiles.\n"
    "- Assign a random integer from 1 to 9 independently to EVERY wall cell so adjacent wall cells almost always have different numbers rather than forming uniform single-number blocks.\n"
    "- Always keep an open path (0) at the edge entrances [0][9], [0][10], [19][9], [19][10], [9][0], [10][0], [9][19], and [10][19], and ensure all of them connect to the main walkable network.\n"
    "- Example: [[2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1], [5, 0, 4, 4, 3, 0, 2, 9, 2, 0, 0, 7, 1, 1, 0, 2, 4, 4, 0, 9], [1, 0, 9, 0, 0, 0, 0, 4, 0, 0, 0, 0, 0, 9, 0, 7, 0, 0, 0, 4], [8, 0, 5, 0, 1, 3, 7, 0, 6, 5, 3, 0, 0, 4, 0, 6, 0, 2, 0, 0], [2, 0, 0, 0, 7, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 6, 0, 6], [5, 0, 1, 0, 8, 0, 9, 2, 7, 0, 2, 9, 5, 0, 6, 4, 2, 1, 0, 4], [5, 0, 2, 0, 0, 0, 4, 2, 0, 0, 7, 0, 0, 0, 5, 0, 0, 0, 0, 8], [6, 0, 3, 6, 0, 0, 0, 0, 0, 0, 6, 0, 4, 5, 2, 0, 3, 9, 4, 3], [8, 0, 0, 7, 0, 5, 9, 4, 0, 0, 0, 0, 6, 0, 0, 0, 1, 0, 0, 0], [0, 0, 0, 4, 0, 1, 0, 0, 0, 0, 0, 0, 6, 0, 7, 5, 2, 0, 4, 0], [0, 0, 0, 0, 0, 6, 0, 4, 8, 7, 8, 0, 0, 0, 3, 0, 0, 0, 5, 0], [3, 0, 4, 9, 0, 0, 0, 9, 0, 0, 5, 0, 7, 7, 6, 0, 4, 0, 0, 0], [3, 0, 9, 8, 0, 2, 1, 2, 0, 0, 3, 0, 3, 0, 0, 0, 7, 2, 7, 0], [7, 0, 0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 9, 0, 5, 0, 0, 0, 9, 0], [1, 2, 9, 0, 5, 6, 0, 2, 5, 7, 0, 0, 3, 0, 8, 1, 5, 0, 9, 0], [3, 0, 0, 0, 0, 0, 0, 9, 0, 2, 0, 0, 0, 0, 0, 0, 5, 0, 0, 0], [9, 4, 3, 0, 6, 3, 0, 9, 0, 9, 1, 0, 6, 8, 1, 0, 0, 0, 2, 6], [5, 0, 0, 0, 4, 0, 0, 0, 0, 0, 1, 0, 4, 0, 0, 0, 0, 0, 2, 0], [2, 0, 8, 2, 9, 0, 3, 3, 8, 0, 0, 0, 9, 0, 3, 5, 0, 0, 9, 0], [7, 0, 0, 0, 0, 0, 4, 0, 9, 0, 0, 4, 5, 7, 6, 0, 0, 0, 0, 0]]"
)


def get_fast_config(model_name: str) -> types.GenerateContentConfig:
    # Gemini 4 Hydrogen uses LOW as its fastest setting; 3.x Flash models support MINIMAL
    level = (
        types.ThinkingLevel.LOW
        if model_name.startswith("gemini-4")
        else types.ThinkingLevel.MINIMAL
    )

    return types.GenerateContentConfig(
        response_mime_type="application/json",
        response_schema=list[list[int]],  # Enforces compact 2D int array output with zero extra tokens
        max_output_tokens=1500,           # Caps runaway generation (a 20x20 grid is ~800-900 tokens)
        temperature=1.0,
        system_instruction=SYSTEM_INSTRUCTION,
        thinking_config=types.ThinkingConfig(thinking_level=level),
    )

current_model_index = 0

@app.route("/ask", methods=["POST"])
def ask():
    global current_model_index
    data = request.json or {}

    if data.get("reset", False):
        current_model_index = 0
        print("Model priority reset to primary model.")

    user_message = data.get("message", "generate chunk")
    prompt = f"{user_message} (Seed: {random.randint(1000, 99999)})"

    last_error = None
    num_models = len(FREE_TIER_MODELS)

    for offset in range(num_models):
        idx = (current_model_index + offset) % num_models
        model_name = FREE_TIER_MODELS[idx]

        try:
            response = client.models.generate_content(
                model=model_name,
                contents=prompt,
                config=get_fast_config(model_name),
            )
            current_model_index = idx
            print(f"Chunk generated successfully using [{model_name}].")
            return jsonify({"reply": response.text, "model_used": model_name})

        except APIError as e:
            last_error = e
            status_code = getattr(e, "code", getattr(e, "status_code", None))

            # 429 = Rate limit/Quota, 404 = Model disabled, 503 = Server Overloaded
            if status_code in (429, 404, 503):
                print(f"[{model_name}] unavailable (HTTP {status_code}), rotating to next model...")
                continue

            print(f"[{model_name}] fatal API error: {e}")
            return jsonify({"reply": "error", "details": str(e)}), status_code or 500

        except Exception as e:
            last_error = e
            print(f"[{model_name}] unexpected error: {e}, rotating to next model...")
            continue

    return jsonify({
        "reply": "error",
        "details": f"All models exhausted or failed. Last error: {last_error}"
    }), 429

if __name__ == "__main__":
    app.run(port=5000, debug=True)

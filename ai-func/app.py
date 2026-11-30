import os
import random
from flask import Flask, request, jsonify
from google import genai
from google.genai import types

app = Flask(__name__)

client = genai.Client(api_key=os.environ["API_KEY"])

def create_new_chat():
    return client.chats.create(
        model="gemini-3-flash-preview",  # Using your preferred model
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            temperature=1.0,
            system_instruction=(
                "You are a game backend. Generate a valid 20x20 2D array of integers representing a colorful top-down city maze.\n"
                "- 0: Walkable corridor / empty space.\n"
                "- 1 to 9: Solid walls representing distinct colored buildings.\n"
                "- Distribute the wall numbers 1 through 9 creatively across the map so neighboring buildings have different colors.\n"
                "- The outer perimeter (row 0, row 19, col 0, col 19) MUST be solid walls (any number between 1 and 9).\n"
                "- Output ONLY the JSON 2D array [[...], [...], ...]."
            )
        )
    )

chat = create_new_chat()

@app.route("/ask", methods=["POST"])
def ask():
    global chat
    try:
        data = request.json or {}
        if data.get("reset", False):
            chat = create_new_chat()
            print("Chat session reset.")

        user_message = data.get("message", "generate maze")
        prompt = f"{user_message} (Random Seed: {random.randint(1000, 99999)})"

        response = chat.send_message(prompt)
        print("Gemini generated map successfully.")
        return jsonify({"reply": response.text})

    except Exception as e:
        print("Gemini Error:", e)
        return jsonify({"reply": "error", "details": str(e)}), 500

if __name__ == "__main__":
    app.run(port=5000, debug=True)
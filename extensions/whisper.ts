#!/usr/bin/env bun
import { z } from "zod";

import { serve } from "./iikb.ts";
import type { Take } from "./iikb.ts";

const url = process.env.TRANSCRIBE_URL ?? "";
const model = process.env.TRANSCRIBE_MODEL ?? "";
const key = process.env.TRANSCRIBE_API_KEY ?? "";

const Heard = z.object({ text: z.string() });

if (url === "" || model === "") {
  throw new Error(
    "Set TRANSCRIBE_URL (an OpenAI-style /audio/transcriptions) and TRANSCRIBE_MODEL",
  );
}

/** A take written down by any OpenAI-style transcription service, your Vocabulary as its prompt. */
export const write = async ({ wav, vocabulary }: Take) => {
  const form = new FormData();

  form.set("file", new Blob([wav], { type: "audio/wav" }), "take.wav");
  form.set("model", model);

  if (vocabulary.length > 0) {
    form.set("prompt", vocabulary.join(", "));
  }

  const response = await fetch(url, {
    method: "POST",
    body: form,
    headers: key === "" ? {} : { authorization: `Bearer ${key}` },
  });

  if (!response.ok) {
    throw new Error(`${url} answered ${response.status}: ${await response.text()}`);
  }

  return Heard.parse(await response.json()).text;
};

export default serve({ name: process.env.NAME ?? "Whisper", voice: { write } });

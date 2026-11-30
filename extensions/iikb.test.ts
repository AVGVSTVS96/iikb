import { expect, test } from "bun:test";

import { z } from "zod";

import { answer } from "./iikb.ts";
import type { Chats, Extension, Field, Photo, Take } from "./iikb.ts";

const sent: [string, string, string, readonly Photo[]][] = [];

const message = (index: number) => ({ from: index % 2 === 1 ? "me" : "notes", text: `${index}` });

const chatsOfNotes: Chats = {
  list: async () => [{ id: "a:1", name: "One", pinned: true }],
  read: async (chat, after) => ({
    version: `${chat}@${after ?? "now"}`,
    messages: Array.from({ length: 50 }, (_, index) => message(index)),
  }),
  send: async (chat, text, id, photos) => {
    sent.push([chat, text, id, photos]);
  },
};

const notes: Extension = { name: "notes", chats: chatsOfNotes };

const call = async (path: string, init?: RequestInit, token?: string) =>
  await answer(notes, new Request(`http://x${path}`, init), token);

const post = async (body: { text: string; id: string; files?: object[] }) =>
  await call("/a%3A1", { method: "POST", body: JSON.stringify(body) });

test("the root says what the extension provides, and lists the chats", async () => {
  expect(await (await call("/")).json()).toEqual({
    name: "notes",
    provides: { chats: "" },
    chats: [{ id: "a:1", name: "One", pinned: true }],
  });
});

test("a chat answers its latest messages, waiting with after", async () => {
  expect(await (await call("/a%3A1?after=7")).json()).toEqual({
    version: "a:1@7",
    messages: Array.from({ length: 40 }, (_, index) => message(index + 10)),
  });
});

test("a post sends its trimmed text with its id", async () => {
  const response = await post({ text: " hi ", id: "m1" });

  expect(response.status).toBe(204);
  expect(sent).toEqual([["a:1", "hi", "m1", []]]);

  const blank = await post({ text: " ", id: "m2" });

  expect(blank.status).toBe(400);
});

test("a post's photos come as their bytes, and a photo needs no words", async () => {
  sent.length = 0;

  const data = Buffer.from("jpeg bytes").toString("base64");

  const response = await post({
    text: "",
    id: "m3",
    files: [{ type: "image/jpeg", data, width: 1600, height: 1200 }],
  });

  expect(response.status).toBe(204);
  expect(sent).toEqual([
    [
      "a:1",
      "",
      "m3",
      [{ type: "image/jpeg", bytes: Buffer.from("jpeg bytes"), width: 1600, height: 1200 }],
    ],
  ]);

  const pdf = await post({ text: "", id: "m4", files: [{ type: "application/pdf", data }] });

  expect(pdf.status).toBe(400);
});

test("a token is checked when there is one", async () => {
  const without = await call("/", {}, "secret");
  const withToken = await call("/", { headers: { authorization: "Bearer secret" } }, "secret");

  expect([without.status, withToken.status]).toEqual([401, 200]);
});

test("an extension's failure answers 502 with its message", async () => {
  const failing: Extension = {
    name: "notes",
    chats: {
      ...chatsOfNotes,
      list: async () => {
        throw new Error("hex is down");
      },
    },
  };

  const response = await answer(failing, new Request("http://x/"));

  expect([response.status, await response.text()]).toEqual([502, "hex is down"]);
});

const heard: Take[] = [];

const whisper: Extension = {
  name: "whisper",
  voice: {
    write: async (take) => {
      heard.push(take);

      return " Hello there. ";
    },
  },
};

interface Said {
  readonly audio?: string;
  readonly seconds: number;
  readonly vocabulary?: readonly string[];
}

const said = async (body: Said) =>
  await answer(
    whisper,
    new Request("http://x/voice", { method: "POST", body: JSON.stringify(body) }),
  );

test("an extension of voice alone provides voice, and lists no chats", async () => {
  const response = await answer(whisper, new Request("http://x/"));

  expect(await response.json()).toEqual({ name: "whisper", provides: { voice: "voice" } });
});

test("voice writes down a take's audio with the vocabulary, and answers what it heard", async () => {
  const audio = Buffer.from("RIFF wav bytes").toString("base64");

  const response = await said({ audio, seconds: 2.5, vocabulary: ["iikb"] });

  expect(await response.json()).toEqual({ text: "Hello there." });
  expect(heard).toEqual([
    { wav: Buffer.from("RIFF wav bytes"), seconds: 2.5, vocabulary: ["iikb"] },
  ]);

  const silent = await said({ seconds: 1 });

  expect(silent.status).toBe(400);
});

test("an extension without chats has no chat to open", async () => {
  const response = await answer(whisper, new Request("http://x/general"));

  expect(response.status).toBe(404);
});

const field: Field = {
  app: "com.apple.MobileSMS",
  field: "f1",
  before: "Running late",
  after: "",
  by: "keyboard",
  kind: "text",
  returnKey: "send",
  at: "2026-11-29T16:00:00.000Z",
};

test("hints answer a field update with a hint, or null for none", async () => {
  const tone: Extension = {
    name: "tone",
    hints: { hint: async ({ before }) => (before.includes("late") ? "Say when." : null) },
  };

  const ask = async (body: Field) => {
    const response = await answer(
      tone,
      new Request("http://x/hints", { method: "POST", body: JSON.stringify(body) }),
    );

    return z.object({ hint: z.string().nullable() }).parse(await response.json());
  };

  expect(await ask(field)).toEqual({ hint: "Say when." });
  expect(await ask({ ...field, before: "On my way" })).toEqual({ hint: null });
});

test("a chat can't take a capability's path", async () => {
  const both: Extension = {
    name: "both",
    voice: { write: async () => "" },
    chats: { ...chatsOfNotes, list: async () => [{ id: "voice", name: "Voice" }] },
  };

  const response = await answer(both, new Request("http://x/"));

  expect(response.status).toBe(502);
});

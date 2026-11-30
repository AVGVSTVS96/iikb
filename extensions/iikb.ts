import { z } from "zod";

export interface Chat {
  readonly id: string;
  readonly name: string;
  readonly line?: string;
  readonly pinned?: boolean;
}

export interface File {
  readonly name: string;
  readonly url: string;
  readonly type?: string;
  readonly width?: number;
  readonly height?: number;
}

export interface Message {
  readonly from: string;
  readonly text: string;
  readonly pending?: boolean;
  readonly files?: readonly File[];
}

export interface Photo {
  readonly type: "image/jpeg" | "image/png";
  readonly bytes: Uint8Array<ArrayBuffer>;
  readonly width?: number;
  readonly height?: number;
}

export interface Messages {
  readonly version: string;
  readonly messages: readonly Message[];
}

export interface Chats {
  readonly list: () => Promise<readonly Chat[]>;
  readonly read: (chat: string, after?: string) => Promise<Messages>;
  readonly send: (
    chat: string,
    text: string,
    id: string,
    photos: readonly Photo[],
  ) => Promise<void>;
}

export interface Take {
  /** The recording as a WAV file: 16 kHz, one channel, 16-bit. */
  readonly wav: Uint8Array<ArrayBuffer>;
  readonly seconds: number;
  /** Your Vocabulary's words, to hear as spelled. */
  readonly vocabulary: readonly string[];
}

export interface Voice {
  /** What was said, as heard: iikb puts your Writing Style and Vocabulary on it. */
  readonly write: (take: Take) => Promise<string>;
}

const Field = z.object({
  app: z.string(),
  field: z.string(),
  before: z.string(),
  after: z.string(),
  by: z.enum(["keyboard", "app"]),
  kind: z.string(),
  returnKey: z.string(),
  at: z.string(),
});

export type Field = z.infer<typeof Field>;

export interface Hints {
  /** A hint for the field as it is now, or null for none. */
  readonly hint: (field: Field) => Promise<string | null>;
}

export interface Extension {
  readonly name: string;
  readonly chats?: Chats;
  readonly voice?: Voice;
  readonly hints?: Hints;
}

/** Where each capability answers, under the extension's address. Chats answer at its root. */
export const paths = { voice: "voice", hints: "hints" } as const;

const reserved: readonly string[] = Object.values(paths);

const SHOWN_LATEST_MESSAGES = 40;

const PHOTOS_AT_MOST = 10;

const Sent = z
  .object({
    text: z.string().trim(),
    id: z.string(),
    files: z
      .array(
        z.object({
          type: z.enum(["image/jpeg", "image/png"]),
          data: z.base64(),
          width: z.int().positive().exactOptional(),
          height: z.int().positive().exactOptional(),
        }),
      )
      .max(PHOTOS_AT_MOST)
      .default([]),
  })
  .refine(({ text, files }) => text !== "" || files.length > 0);

const Said = z.object({
  audio: z.base64(),
  seconds: z.number().nonnegative(),
  vocabulary: z.array(z.string()).default([]),
});

const status = (code: number) => new Response(null, { status: code });

const parsed = async <T>(request: Request, schema: z.ZodType<T>) =>
  schema.safeParse(await request.json().catch(() => null));

const provides = (extension: Extension) => ({
  ...(extension.chats && { chats: "" }),
  ...(extension.voice && { voice: paths.voice }),
  ...(extension.hints && { hints: paths.hints }),
});

const manifest = async (extension: Extension) => {
  const chats = await extension.chats?.list();
  const taken = chats?.find(({ id }) => reserved.includes(id));

  if (taken) {
    throw new Error(`A chat can't be called "${taken.id}": that's where ${taken.id} answers`);
  }

  return Response.json({
    name: extension.name,
    provides: provides(extension),
    ...(chats && { chats }),
  });
};

const voice = async ({ write }: Voice, request: Request) => {
  const said = await parsed(request, Said);

  if (!said.success) {
    return new Response("Send { audio, seconds, vocabulary? }", { status: 400 });
  }

  const { audio, seconds, vocabulary } = said.data;

  const text = await write({ wav: Buffer.from(audio, "base64"), seconds, vocabulary });

  return Response.json({ text: text.trim() });
};

const hints = async ({ hint }: Hints, request: Request) => {
  const field = await parsed(request, Field);

  if (!field.success) {
    return new Response("Send a field update (docs/sources.md)", { status: 400 });
  }

  return Response.json({ hint: await hint(field.data) });
};

const chat = async (chats: Chats, request: Request, id: string, after: string | null) => {
  if (request.method === "GET") {
    const { version, messages } = await chats.read(id, after ?? undefined);

    return Response.json({ version, messages: messages.slice(-SHOWN_LATEST_MESSAGES) });
  }

  if (request.method !== "POST") {
    return status(405);
  }

  const sent = await parsed(request, Sent);

  if (!sent.success) {
    return new Response("Send { text, id, files? }", { status: 400 });
  }

  const { text, id: message, files } = sent.data;

  const photos = files.map(({ data, ...photo }) => ({
    ...photo,
    bytes: Buffer.from(data, "base64"),
  }));

  await chats.send(id, text, message, photos);

  return status(204);
};

const route = async (
  extension: Extension,
  request: Request,
  path: string,
  after: string | null,
) => {
  if (path === "") {
    return request.method === "GET" ? await manifest(extension) : status(405);
  }

  if (path === paths.voice && extension.voice) {
    return request.method === "POST" ? await voice(extension.voice, request) : status(405);
  }

  if (path === paths.hints && extension.hints) {
    return request.method === "POST" ? await hints(extension.hints, request) : status(405);
  }

  return extension.chats ? await chat(extension.chats, request, path, after) : status(404);
};

export const answer = async (extension: Extension, request: Request, token = "") => {
  if (token !== "" && request.headers.get("authorization") !== `Bearer ${token}`) {
    return status(401);
  }

  const url = new URL(request.url);

  try {
    return await route(
      extension,
      request,
      decodeURIComponent(url.pathname.slice(1)),
      url.searchParams.get("after"),
    );
  } catch (error) {
    return new Response(error instanceof Error ? error.message : String(error), { status: 502 });
  }
};

/** Serves `extension` on Bun, at `HOST` (127.0.0.1) and `PORT` (2593), checking `IIKB_TOKEN` when it's set. */
export const serve = (extension: Extension) => ({
  hostname: process.env.HOST ?? "127.0.0.1",
  port: Number(process.env.PORT ?? "2593"),
  idleTimeout: 255,
  fetch: async (request: Request) => await answer(extension, request, process.env.IIKB_TOKEN),
});

/** An extension of chats alone, as extensions were first written. */
export const chats = ({ name, list, read, send }: Chats & { readonly name: string }) =>
  serve({ name, chats: { list, read, send } });

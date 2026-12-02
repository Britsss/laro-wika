import { readPdfRoster } from './pdf-roster.ts';

self.onmessage = async (event: MessageEvent<ArrayBuffer>) => {
  try {
    self.postMessage(await readPdfRoster(event.data));
  } catch {
    self.postMessage(null);
  }
};

declare module "*.wav" {
  const src: string;
  export default src;
}

declare const require: { context(folder: string, deep: boolean, match: RegExp): (path: string) => string };

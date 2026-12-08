import { Config } from "@remotion/cli/config";

// The screenshots and logo are the website's; there is one copy of each.
Config.setPublicDir("../web/public");
Config.setVideoImageFormat("jpeg");
Config.setJpegQuality(95);
Config.setCrf(16);

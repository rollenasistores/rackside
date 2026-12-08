import { redirect } from "next/navigation";
import { site } from "@/lib/site";

/**
 * The address the app asks for updates. The list itself is published with each release;
 * keeping the address here means the releases can move without stranding installed copies.
 */
export function GET() {
  redirect(`${site.repo}/releases/latest/download/appcast.xml`);
}

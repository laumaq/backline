// /landing -> / (la landing vit à la racine)
import { redirect } from "next/navigation";

export default function LandingRedirect() {
  redirect("/");
}

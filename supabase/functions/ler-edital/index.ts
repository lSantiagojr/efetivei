import { createClient } from "npm:@supabase/supabase-js@2";
import { createHandler } from "./handler.ts";

Deno.serve(createHandler((key) => Deno.env.get(key) ?? "", createClient));

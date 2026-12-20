#!/usr/bin/env node

import { Command } from "commander";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import readline from "node:readline";

const VERSION = "1.0.0";
const DEFAULT_API_BASE = "https://vpn-gateway.vercel.app";
const CONFIG_DIR = path.join(os.homedir(), ".vpn-tool");
const AUTH_FILE = path.join(CONFIG_DIR, "auth.json");
const SESSION_FILE = path.join(CONFIG_DIR, "session");
const API_BASE = (process.env.VPN_API_BASE || DEFAULT_API_BASE).replace(/\/+$/, "");

function ensureConfig() {
  fs.mkdirSync(CONFIG_DIR, {
    recursive: true,
    mode: 0o700
  });
}

function hashPin(pin) {
  return crypto
    .createHash("sha256")
    .update(pin)
    .digest("hex");
}

function registered() {
  return fs.existsSync(AUTH_FILE);
}

function loggedIn() {
  return (
    fs.existsSync(SESSION_FILE) &&
    fs.readFileSync(SESSION_FILE, "utf8").trim() === "logged_in"
  );
}

function loadAuth() {
  if (!registered()) return null;

  try {
    return JSON.parse(fs.readFileSync(AUTH_FILE, "utf8"));
  } catch {
    return null;
  }
}

function ask(question) {
  const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout
  });

  return new Promise((resolve) => {
    rl.question(question, (answer) => {
      rl.close();
      resolve(answer.trim());
    });
  });
}

function requireLogin() {
  if (!registered()) {
    console.error("Not registered. Run: vpn-tool auth register");
    process.exit(1);
  }

  if (!loggedIn()) {
    console.error("Not logged in. Run: vpn-tool auth login");
    process.exit(1);
  }
}

async function apiRequest(method, endpoint) {
  try {
    const response = await fetch(`${API_BASE}${endpoint}`, {
      method,
      headers: {
        Accept: "application/json"
      }
    });

    const text = await response.text();
    let body;
    try {
      body = JSON.parse(text);
    } catch {
      body = text;
    }

    console.log(
      JSON.stringify(
        {
          status: response.status,
          body
        },
        null,
        2
      )
    );

    if (!response.ok) {
      process.exitCode = 1;
    }
  } catch (error) {
    console.error(
      JSON.stringify(
        {
          status: 0,
          body: {
            error: error.message
          }
        },
        null,
        2
      )
    );
    process.exitCode = 1;
  }
}

const program = new Command();

program
  .name("vpn-tool")
  .description("VPN Gateway Manager CLI")
  .version(VERSION);

const auth = program
  .command("auth")
  .description("Authentication commands");

auth
  .command("register")
  .description("Register a new PIN")
  .action(async () => {
    if (registered()) {
      console.error("PIN already registered.");
      process.exit(1);
    }

    const pin = await ask("Enter new PIN: ");
    if (!pin) {
      console.error("PIN cannot be empty.");
      process.exit(1);
    }

    const confirm = await ask("Confirm new PIN: ");
    if (pin !== confirm) {
      console.error("PINs do not match.");
      process.exit(1);
    }

    ensureConfig();

    fs.writeFileSync(
      AUTH_FILE,
      JSON.stringify(
        {
          version: 1,
          pin_hash: hashPin(pin)
        },
        null,
        2
      ),
      { mode: 0o600 }
    );

    fs.writeFileSync(SESSION_FILE, "logged_out");

    console.log("PIN registered successfully.");
    console.log("Run: vpn-tool auth login");
  });

auth
  .command("login")
  .description("Login with PIN")
  .action(async () => {
    if (!registered()) {
      console.error("No PIN registered. Run: vpn-tool auth register");
      process.exit(1);
    }

    const authData = loadAuth();
    const pin = await ask("Enter PIN: ");

    if (!authData || authData.pin_hash !== hashPin(pin)) {
      console.error("Invalid PIN.");
      process.exit(1);
    }

    ensureConfig();
    fs.writeFileSync(SESSION_FILE, "logged_in");
    console.log("Login successful.");
  });

auth
  .command("logout")
  .description("Logout")
  .action(async () => {
    if (!registered()) {
      console.error("No PIN registered.");
      process.exit(1);
    }

    const authData = loadAuth();
    const pin = await ask("Enter PIN: ");

    if (!authData || authData.pin_hash !== hashPin(pin)) {
      console.error("Invalid PIN.");
      process.exit(1);
    }

    fs.writeFileSync(SESSION_FILE, "logged_out");
    console.log("Logout successful.");
  });

auth
  .command("status")
  .description("Show authentication status")
  .action(() => {
    console.log(`Registered: ${registered() ? "yes" : "no"}`);
    console.log(`Logged in:  ${loggedIn() ? "yes" : "no"}`);
  });

auth
  .command("reset")
  .description("Reset PIN")
  .action(async () => {
    if (!registered()) {
      console.error("No PIN registered.");
      process.exit(1);
    }

    const authData = loadAuth();
    const current = await ask("Enter current PIN: ");

    if (!authData || authData.pin_hash !== hashPin(current)) {
      console.error("Invalid current PIN.");
      process.exit(1);
    }

    const newPin = await ask("Enter new PIN: ");
    if (!newPin) {
      console.error("New PIN cannot be empty.");
      process.exit(1);
    }

    const confirm = await ask("Confirm new PIN: ");
    if (newPin !== confirm) {
      console.error("PINs do not match.");
      process.exit(1);
    }

    fs.writeFileSync(
      AUTH_FILE,
      JSON.stringify(
        {
          version: 1,
          pin_hash: hashPin(newPin)
        },
        null,
        2
      )
    );

    fs.writeFileSync(SESSION_FILE, "logged_out");
    console.log("PIN reset successfully.");
  });

auth
  .command("remove")
  .description("Remove authentication")
  .action(async () => {
    if (!registered()) {
      console.error("No PIN registered.");
      process.exit(1);
    }

    const authData = loadAuth();
    const pin = await ask("Enter PIN: ");

    if (!authData || authData.pin_hash !== hashPin(pin)) {
      console.error("Invalid PIN.");
      process.exit(1);
    }

    fs.rmSync(AUTH_FILE, { force: true });
    fs.rmSync(SESSION_FILE, { force: true });
    console.log("Authentication removed.");
  });

program
  .command("healthz")
  .description("Check API health")
  .action(() => {
    requireLogin();
    return apiRequest("GET", "/api/healthz");
  });

program
  .command("countries")
  .description("List VPN countries")
  .action(() => {
    requireLogin();
    return apiRequest("GET", "/api/vpn/countries");
  });

for (const command of ["create", "connect", "disconnect"]) {
  program
    .command(command)
    .description(`${command} VPN`)
    .requiredOption("--country <code>", "Country code")
    .action(({ country }) => {
      requireLogin();
      return apiRequest(
        "POST",
        `/api/vpn/${command}?countryCode=${encodeURIComponent(country)}`
      );
    });
}

program
  .command("status")
  .description("Get VPN status")
  .requiredOption("--country <code>", "Country code")
  .action(({ country }) => {
    requireLogin();
    return apiRequest(
      "GET",
      `/api/vpn/status?countryCode=${encodeURIComponent(country)}`
    );
  });

program
  .command("test")
  .description("Test API delay")
  .option("--ms <ms>", "Milliseconds", "100")
  .action(({ ms }) => {
    requireLogin();
    return apiRequest(
      "GET",
      `/api/vpn/test/sleep?ms=${encodeURIComponent(ms)}`
    );
  });

program
  .command("ip")
  .description("Get VPN IP addresses")
  .requiredOption("--country <code>", "Country code")
  .option("--count <count>", "Number of IPs", "10")
  .action(({ country, count }) => {
    requireLogin();
    return apiRequest(
      "POST",
      `/api/vpn/ip?countryCode=${encodeURIComponent(country)}&count=${encodeURIComponent(count)}`
    );
  });

program.parseAsync(process.argv);

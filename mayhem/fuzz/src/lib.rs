//! Fuzz-only shim: upstream lib.rs with every module public (modules are symlinked from ../../../src).
#![allow(dead_code)]
#![allow(unknown_lints)]
// #![feature(tool_lints)]
extern crate errno;
extern crate exec;
extern crate glob;
extern crate libc;
extern crate lineread;
extern crate nix;
extern crate regex;
extern crate rusqlite;

#[macro_use]
extern crate lazy_static;
extern crate pest;
#[macro_use]
extern crate pest_derive;

pub mod ctime;
pub mod types;

#[macro_use]
pub mod tlog;
#[macro_use]
pub mod tools;

pub mod builtins;
pub mod calculator;
pub mod core;
pub mod execute;
pub mod history;
pub mod jobc;
pub mod libs;
pub mod parsers;
pub mod rcfile;
pub mod scripting;
pub mod shell;
pub mod signals;


//
//  SharedAppStateTests.swift
//  logic-core
//

import Testing

/// Suites that read or write `AppState.shared` are nested here, so they never run in parallel with each other.
/// `.serialized` on a parent suite applies to every test of its nested suites.
@Suite(.serialized)
struct SharedAppStateTests {}

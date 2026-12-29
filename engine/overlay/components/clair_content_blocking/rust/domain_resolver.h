// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_RUST_DOMAIN_RESOLVER_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_RUST_DOMAIN_RESOLVER_H_

#include <stddef.h>

#include "third_party/rust/cxx/v1/cxx.h"

// Called by the clair_adblock crate, on any thread.
namespace clair::adblock {

// Where in `host` its registrable domain starts: it runs to the host's end. 0
// when the host has none, as an IP address or "localhost", so that the whole
// host is its own site. Counts private registries ("github.io"), as Clair does
// wherever it says "site".
size_t DomainStart(rust::Str host);

// Whether `host` is only a registry, such as "co.uk": too broad for a rule.
bool IsRegistry(rust::Str host);

}  // namespace clair::adblock

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_RUST_DOMAIN_RESOLVER_H_

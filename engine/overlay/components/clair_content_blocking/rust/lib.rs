// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

//! What Clair's content blocking uses of Brave's adblock-rust, and nothing
//! more: building an engine from the text of filter lists, and asking it about
//! requests and pages. No type of the `adblock` crate crosses the bridge.
//!
//! An `Engine` may be built on one thread and used on another.

use std::collections::HashSet;
use std::sync::{Arc, Once};

use adblock::cosmetic_filter_cache::ProceduralOrActionFilter;
use adblock::lists::{FilterSet, ParseOptions};
use adblock::request::Request;
use adblock::resources::{
    InMemoryResourceStorage, PermissionMask, Resource, ResourceImpl, ResourceStorageBackend,
};
use adblock::url_parser::ResolvesDomain;
use cxx::{CxxString, CxxVector};

#[cxx::bridge(namespace = "clair::adblock")]
mod ffi {
    /// The engine's answer for a request.
    struct RequestMatch {
        /// Whether to block it.
        blocked: bool,
        /// For a blocked request, a `data:` URL to answer it with in place of
        /// failing it. Empty for none.
        redirect: String,
    }

    /// A `:style()` rule that plain CSS can carry out.
    struct StyleRule {
        selector: String,
        /// Declarations, as they go between the braces.
        style: String,
    }

    /// What to do in a page, before its first script runs.
    struct PageResources {
        /// CSS selectors of elements to hide.
        hide_selectors: Vec<String>,
        style_rules: Vec<StyleRule>,
        /// Rules a script has to carry out, each as JSON.
        procedural_actions: Vec<String>,
        /// Generic selectors that don't apply to the page, for
        /// `generic_selectors`.
        exceptions: Vec<String>,
        /// The scriptlets to run, as one script. Empty for none.
        injected_script: String,
        /// Whether the page is exempt from generic selectors.
        generic_hide_disabled: bool,
    }

    extern "Rust" {
        /// uBlock Origin's scriptlets and redirect resources. Engines share
        /// one copy.
        type Resources;
        /// Reads `resources.json`: an array of the `adblock` crate's
        /// resources. Sets `error` for what it can't read, and gives the rest.
        fn load_resources(json: &[u8], error: &mut String) -> Box<Resources>;
        fn count(self: &Resources) -> usize;

        /// The lists an engine is to be built from.
        type EngineBuilder;
        fn new_engine_builder() -> Box<EngineBuilder>;
        /// Adds a list. `trusted` lets its rules name the scriptlets that
        /// `resources.json` marks as for trusted lists only.
        fn add_list(self: &mut EngineBuilder, text: &[u8], trusted: bool);
        /// Builds the engine. Takes about 0.1 s for 175,000 lines.
        fn build_engine(builder: Box<EngineBuilder>, resources: &Resources) -> Box<Engine>;

        type Engine;
        /// Whether to block a request for `url` that a page or frame at
        /// `source_url` makes. `source_url` is empty when nothing is known of
        /// it, which counts as another site. `request_type` is one of the
        /// lists' option names, such as "script" or "sub_frame".
        fn check_request(
            self: &Engine,
            url: &CxxString,
            source_url: &CxxString,
            request_type: &CxxString,
        ) -> RequestMatch;
        /// The policies `$csp` rules add to a response, separated by commas as
        /// in the header. Empty for none. One that would report to a server is
        /// left out. `request_type` is "main_frame" or
        /// "sub_frame".
        fn csp_directives(
            self: &Engine,
            url: &CxxString,
            source_url: &CxxString,
            request_type: &CxxString,
        ) -> String;
        /// What to hide and run in a page at `url`.
        fn page_resources(self: &Engine, url: &CxxString) -> PageResources;
        /// The generic selectors that hide something with one of these classes
        /// or IDs.
        fn generic_selectors(
            self: &Engine,
            classes: &CxxVector<CxxString>,
            ids: &CxxVector<CxxString>,
            exceptions: &CxxVector<CxxString>,
        ) -> Vec<String>;
    }

    unsafe extern "C++" {
        include!("components/clair_content_blocking/rust/domain_resolver.h");

        fn DomainStart(host: &str) -> usize;
        fn IsRegistry(host: &str) -> bool;
    }
}

use ffi::{PageResources, RequestMatch, StyleRule};

/// The permission of trusted scriptlets, and of the lists that may name them.
/// `resources.json` holds the same bit.
const TRUSTED: PermissionMask = PermissionMask::from_bits(1);

/// Makes the `adblock` crate agree with Chromium about what a site is.
struct ChromiumDomains;

impl ResolvesDomain for ChromiumDomains {
    fn get_host_domain(&self, host: &str) -> (usize, usize) {
        (ffi::DomainStart(host), host.len())
    }

    fn is_public_suffix(&self, domain: &str) -> bool {
        ffi::IsRegistry(domain)
    }
}

/// The crate panics when it parses a list or a request without a resolver.
fn ensure_domain_resolver() {
    static ONCE: Once = Once::new();
    ONCE.call_once(|| {
        let _ = adblock::url_parser::set_domain_resolver(Box::new(ChromiumDomains));
    });
}

#[derive(Clone, Default)]
struct SharedStorage(Arc<InMemoryResourceStorage>);

impl ResourceStorageBackend for SharedStorage {
    fn get_resource(&self, name: &str) -> Option<ResourceImpl> {
        self.0.get_resource(name)
    }
}

pub struct Resources {
    storage: SharedStorage,
    count: usize,
}

fn load_resources(json: &[u8], error: &mut String) -> Box<Resources> {
    let resources: Vec<Resource> = serde_json::from_slice(json).unwrap_or_else(|e| {
        *error = e.to_string();
        Vec::new()
    });
    let mut storage = InMemoryResourceStorage::default();
    let mut count = 0;
    // Not `from_resources`, which leaves out what it can't add without a word.
    for resource in resources {
        let name = resource.name.clone();
        match storage.add_resource(resource) {
            Ok(()) => count += 1,
            Err(e) => *error += &format!("{name}: {e:?}; "),
        }
    }
    Box::new(Resources { storage: SharedStorage(Arc::new(storage)), count })
}

impl Resources {
    fn count(&self) -> usize {
        self.count
    }
}

pub struct EngineBuilder(FilterSet);

fn new_engine_builder() -> Box<EngineBuilder> {
    ensure_domain_resolver();
    Box::new(EngineBuilder(FilterSet::new(false)))
}

impl EngineBuilder {
    fn add_list(&mut self, text: &[u8], trusted: bool) {
        let permissions = if trusted { TRUSTED } else { PermissionMask::default() };
        self.0.add_filter_list(
            String::from_utf8_lossy(text).into_owned(),
            ParseOptions { permissions, ..Default::default() },
        );
    }
}

pub struct Engine(adblock::Engine);

fn build_engine(builder: Box<EngineBuilder>, resources: &Resources) -> Box<Engine> {
    let mut engine = adblock::Engine::new_with_filter_set(builder.0);
    engine.use_resource_storage(resources.storage.clone());
    Box::new(Engine(engine))
}

/// `None` when either URL can't be parsed, which no rule can match.
fn request(url: &CxxString, source_url: &CxxString, request_type: &CxxString) -> Option<Request> {
    Request::new(
        &url.to_string_lossy(),
        &source_url.to_string_lossy(),
        &request_type.to_string_lossy(),
        "",
    )
    .ok()
}

fn strings<C: FromIterator<String>>(values: &CxxVector<CxxString>) -> C {
    values.iter().map(|value| value.to_string_lossy().into_owned()).collect()
}

/// In an order that doesn't change from one page load to the next.
fn sorted(values: HashSet<String>) -> Vec<String> {
    let mut values: Vec<String> = values.into_iter().collect();
    values.sort_unstable();
    values
}

/// Whether a list may add this policy to a page. One that reports would tell
/// its server which pages the user visits, so uBlock Origin refuses it too, and
/// a control character could end the header and start another.
fn is_safe_policy(policy: &str) -> bool {
    !policy.chars().any(char::is_control)
        && !policy.split(';').any(|directive| {
            let name = directive.trim_start().as_bytes();
            name.len() >= 7 && name[..7].eq_ignore_ascii_case(b"report-")
        })
}

impl Engine {
    fn check_request(
        &self,
        url: &CxxString,
        source_url: &CxxString,
        request_type: &CxxString,
    ) -> RequestMatch {
        let Some(request) = request(url, source_url, request_type) else {
            return RequestMatch { blocked: false, redirect: String::new() };
        };
        let result = self.0.check_network_request(&request);
        let blocked = result.should_block();
        // The crate names a redirect for a request it doesn't block, too
        // (`$redirect-rule`), which only says what to answer if one were.
        let redirect = if blocked { result.redirect.unwrap_or_default() } else { String::new() };
        RequestMatch { blocked, redirect }
    }

    fn csp_directives(
        &self,
        url: &CxxString,
        source_url: &CxxString,
        request_type: &CxxString,
    ) -> String {
        request(url, source_url, request_type)
            .and_then(|request| self.0.get_csp_directives(&request))
            .map(|policies| {
                let safe: Vec<&str> = policies.split(',').filter(|p| is_safe_policy(p)).collect();
                safe.join(",")
            })
            .unwrap_or_default()
    }

    fn page_resources(&self, url: &CxxString) -> PageResources {
        let resources = self.0.url_cosmetic_resources(&url.to_string_lossy());
        let mut style_rules = Vec::new();
        let mut procedural_actions = sorted(resources.procedural_actions);
        procedural_actions.retain(|json| {
            let css = serde_json::from_str::<ProceduralOrActionFilter>(json)
                .ok()
                .and_then(|filter| filter.as_css());
            if let Some((selector, style)) = css {
                style_rules.push(StyleRule { selector, style });
                return false;
            }
            true
        });
        PageResources {
            hide_selectors: sorted(resources.hide_selectors),
            style_rules,
            procedural_actions,
            exceptions: sorted(resources.exceptions),
            injected_script: resources.injected_script,
            generic_hide_disabled: resources.generichide,
        }
    }

    fn generic_selectors(
        &self,
        classes: &CxxVector<CxxString>,
        ids: &CxxVector<CxxString>,
        exceptions: &CxxVector<CxxString>,
    ) -> Vec<String> {
        self.0.hidden_class_id_selectors(
            strings::<Vec<String>>(classes),
            strings::<Vec<String>>(ids),
            &strings(exceptions),
        )
    }
}

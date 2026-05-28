import { SchemaRuntime, type SiteSchema } from '@madhare/library-v2';

const CONFLUX_SCHEMA: SiteSchema = {
  name: 'Conflux',
  // Conflux uses Mad Hare tokens with a possible primary override at tenant level.
  // tokens: { primary: '#3b6fb3' },  // example override
  page: [
    {
      component: 'site-header',
      props: {
        brand: { label: 'Conflux', href: '/' },
        links: [
          { label: 'Install', href: '#install' },
          { label: 'Workbench', href: '#workbench' },
          { label: 'Docs', href: 'http://localhost:4300' },
        ],
        cta: { label: 'Open operator UI', href: '#operator' },
      },
    },
    {
      component: 'section-container',
      props: { surface: 'page', padding: 'l', maxWidth: 'wide', anchor: 'install' },
      slots: {
        children: [
          {
            component: 'hero-split',
            props: { orientation: 'media-right' },
            slots: {
              copy: [
                {
                  component: 'heading-block',
                  props: {
                    eyebrow: 'Conflux',
                    heading: 'Documents that compose, not just publish.',
                    subheading:
                      'A sibling system to the Mad Hare platform — same component contract, different primitives. Local-first, agent-native.',
                  },
                },
                {
                  component: 'button',
                  props: {
                    label: 'Install Conflux',
                    href: '#install-steps',
                    variant: 'primary',
                    accent: true,
                  },
                },
              ],
              media: {
                component: 'node-diagram',
                props: {
                  hub: { label: 'Conflux' },
                  spokes: [
                    { label: 'Planner' },
                    { label: 'Registry' },
                    { label: 'Run engine' },
                    { label: 'Agents' },
                    { label: 'Policies' },
                    { label: 'Operator' },
                  ],
                },
              },
            },
          },
        ],
      },
    },
    {
      component: 'section-container',
      props: { surface: 'elevated', padding: 'm', maxWidth: 'wide', anchor: 'workbench' },
      slots: {
        children: [
          {
            component: 'heading-block',
            props: {
              eyebrow: 'Operator workbench',
              heading: 'Where live state lives.',
              subheading:
                'Run history, retriever traces, agent inspection — the live-data part of Conflux. Schema runtime hosts the shell; specialized components own the streaming.',
              align: 'center',
            },
          },
          {
            component: 'card-grid',
            props: { layout: '3col' },
            slots: {
              cards: [
                {
                  component: 'card',
                  props: {
                    eyebrow: 'Runs',
                    heading: 'Live runs',
                    body: 'Stream run state. Pause, resume, inspect. Wraps the runtime’s SSE feed.',
                  },
                },
                {
                  component: 'card',
                  props: {
                    eyebrow: 'Registry',
                    heading: 'Agent registry',
                    body: 'Browse installed agents, their packages, their versions. Trigger upgrades.',
                  },
                },
                {
                  component: 'card',
                  props: {
                    eyebrow: 'Retrieval',
                    heading: 'Retriever traces',
                    body: 'For each query: chunks retrieved, scores, why each won. Tied to the corpus.',
                  },
                },
              ],
            },
          },
        ],
      },
    },
    {
      component: 'section-container',
      props: { surface: 'page', padding: 'm', anchor: 'operator' },
      slots: {
        children: [
          {
            component: 'heading-block',
            props: {
              eyebrow: 'Open question',
              heading: 'Live-data components inside schemas.',
              subheading:
                'Schemas render at request time; Conflux needs streaming state. The current direction (option 1) is schema-shell + specialized live components in the registry. This is the headline open decision; see canonical/mh-next/open-questions.md.',
            },
          },
          {
            component: 'prose-block',
            props: {
              body: [
                'Until the live-data model lands, this tenant only ships the public surfaces (install, marketing) as pure schema documents. The operator workbench is stubbed pending the ADR.',
              ],
            },
          },
        ],
      },
    },
    {
      component: 'site-footer',
      props: {
        links: [
          { label: 'Install', href: '#install' },
          { label: 'Docs', href: 'http://localhost:4300' },
          { label: 'Source (mh-conflux)', href: '#source' },
        ],
        copyright: `© ${new Date().getFullYear()} Mad Hare — Conflux`,
      },
    },
  ],
};

export default function ConfluxHome() {
  return <SchemaRuntime schema={CONFLUX_SCHEMA} />;
}

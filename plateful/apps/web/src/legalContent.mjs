export const SUPPORT_EMAIL = 'support@propernoun.studio';
export const LEGAL_EFFECTIVE_DATE = 'November 2026';

export const legalDocuments = {
  privacy: {
    eyebrow: 'PRIVACY POLICY',
    title: 'Your protocol stays yours.',
    updated: LEGAL_EFFECTIVE_DATE,
    lead: 'Along is designed as a local-first peptide protocol tracker. Your schedules, dose logs, injection sites, notes, and manual Vault records are stored on your iPhone by default.',
    sections: [
      {
        heading: '1. Data stored on your device',
        paragraphs: [
          'By default, everything you enter in Along — including peptide names, user-entered dose amounts, schedules, dose timestamps, injection site selections, notes, optional check-ins, symptoms, weight entries and goals, and manual Vault records (vials and bacteriostatic water bottles) — is stored locally on your device.',
          'You can export a JSON backup, share selected records as PDF or CSV, or delete local records in Settings. These files are unencrypted. Review the contents and recipient before sharing.',
        ],
      },
      {
        heading: '2. Optional account sign-in & cloud backup',
        paragraphs: [
          'If you choose to sign in with Apple, Google, or email and password, Along uses Firebase Authentication to verify your account and Cloud Firestore to store an encrypted-in-transit backup scoped strictly to your account ID so you can restore your Along data across devices.',
          'You can permanently delete your account and its cloud backup directly inside Along under Settings → Account. Deleting an account removes your cloud backup document, local account files, and authentication identity.',
        ],
      },
      {
        heading: '3. Optional Apple Health weight import',
        paragraphs: [
          'Weight tracking is optional. When you request an import, Along asks for permission to read only body weight. Along never writes to Apple Health. Confirmed weigh-ins become entries that can appear in exports and account backups. Revoking permission stops new reads. You can remove previously imported entries in Along. HealthKit data is never used for advertising, profiling, or shared with data brokers.',
        ],
      },
      {
        heading: '4. Optional aggregate product milestones',
        paragraphs: [
          'Usage sharing is off by default and strictly opt-in. If you choose to opt in, Along sends only six non-sensitive aggregate milestone names (such as app opened, setup completed, or first log) with a platform label (ios) to our event collector.',
          'Along never includes peptide names, dose amounts, schedules, notes, injection sites, Vault contents, weight values, email addresses, or user identifiers in analytics events. You can turn sharing off at any time in Settings.',
        ],
      },
      {
        heading: '5. Optional Ask Along online mode',
        paragraphs: [
          'Ask Along works offline using the built-in guide and, on supported devices, Apple on-device Foundation Models. Online mode is disabled unless you explicitly consent for that conversation.',
          'When online mode is enabled, only the typed question and the previous non-sensitive topic key are sent to classify the app help topic under a zero-data-retention provider configuration. Your records are never uploaded for topic routing; answers are assembled locally on your iPhone.',
        ],
      },
      {
        heading: '6. Subscriptions & crash diagnostics',
        paragraphs: [
          'Memberships are processed by Apple through the App Store (StoreKit) with Superwall paywall orchestration. Along receives subscription status from Apple StoreKit on your device and never sees or stores your payment card details.',
          'When enabled in a release build, Firebase Crashlytics collects crash stack traces to fix app instability. Firebase Analytics, ad tracking, and third-party ad SDKs are not enabled.',
        ],
      },
      {
        heading: '7. Web preview & contact',
        paragraphs: [
          'This website stores no cookies, sets no browser storage, and collects no email address while the waitlist remains closed. For privacy questions or data deletion help, contact us at ' + SUPPORT_EMAIL + '.',
        ],
      },
    ],
  },

  terms: {
    eyebrow: 'TERMS OF SERVICE',
    title: 'Clear boundaries, plain terms.',
    updated: LEGAL_EFFECTIVE_DATE,
    lead: 'These Terms of Service govern your use of the Along iPhone app and website. By using Along, you confirm that you are at least 18 years old and agree to these terms.',
    sections: [
      {
        heading: '1. Supporting record-keeping tool — not medical advice',
        paragraphs: [
          'Along is a personal record-keeping notebook for adults tracking their own peptide protocols. Along does not sell, supply, prescribe, recommend, or replace peptides, medications, or clinical care.',
          'Along never suggests a peptide, dose amount, schedule, reconstitution volume, concentration, discard date, or cycle length. All amounts, schedules, injection sites, and manual Vault records are entered solely by you. Always consult a qualified healthcare professional for medical, dosing, or safety questions.',
        ],
      },
      {
        heading: '2. Manual Vault storage',
        paragraphs: [
          'Vault is a manual inventory notebook for vials and bacteriostatic water bottles. Logging a dose never deducts from a vial, and marking a vial as mixed never subtracts from a water bottle. Along does not compute concentration, remaining milligrams, doses remaining, or syringe units per dose.',
        ],
      },
      {
        heading: '3. Free plan and Along Plus',
        paragraphs: [
          'Along is free to use with one active peptide. Along Plus is an optional auto-renewing yearly or monthly subscription purchased through the Apple App Store. It adds more peptides, the 4-week summary, backups, CSV export, vials and injection site history. Without Along Plus, extra peptides are paused, never deleted.',
          'The yearly plan may include a 7-day free trial for new subscribers when the App Store offers one. Unless you cancel at least 24 hours before the trial ends, it becomes a paid yearly subscription. The monthly plan has no free trial.',
          'Payment is charged to your Apple Account at confirmation of purchase, or when a free trial ends. Your membership renews automatically at the same interval unless you cancel at least 24 hours before the end of the current billing period in your iPhone Settings → Apple Account → Subscriptions. Billing, cancellation, and refund requests are handled directly by Apple under App Store policies.',
        ],
      },
      {
        heading: '4. Your data & backups',
        paragraphs: [
          'You retain full ownership of the records you enter in Along. Because Along defaults to on-device storage, you are responsible for keeping backups (via in-app JSON export or optional account cloud backup) before erasing or replacing your device.',
        ],
      },
      {
        heading: '5. Disclaimers & limitation of liability',
        paragraphs: [
          'Along is provided "as is" and "as available" without warranties of any kind, whether express or implied. To the maximum extent permitted by law, we are not liable for any clinical outcomes, missed reminders, data loss, or indirect damages arising from use of the app.',
        ],
      },
      {
        heading: '6. Changes & contact',
        paragraphs: [
          'We may update these terms as Along evolves and will revise the effective date above when changes take effect. Questions about these terms can be sent to ' + SUPPORT_EMAIL + '.',
        ],
      },
    ],
  },

  eula: {
    eyebrow: 'END-USER LICENSE AGREEMENT',
    title: 'iOS App License Agreement.',
    updated: LEGAL_EFFECTIVE_DATE,
    lead: 'This End-User License Agreement ("EULA") is concluded solely between you and Proper Noun Studio ("Licensor"), not with Apple Inc. ("Apple"). Licensor is solely responsible for the Along iOS application and its content.',
    sections: [
      {
        heading: '1. Scope of license',
        paragraphs: [
          'Licensor grants you a limited, non-transferable, non-exclusive license to download and use Along on any Apple-branded products that you own or control, as permitted by the Usage Rules set forth in the Apple Media Services Terms and Conditions.',
          'You may not distribute, reverse engineer, decompile, rent, lease, or sublicense the application except where expressly permitted by applicable law.',
        ],
      },
      {
        heading: '2. Maintenance and support',
        paragraphs: [
          'Licensor is solely responsible for providing any maintenance and support services for Along as specified in this EULA or required under applicable law. You and Licensor acknowledge that Apple has no obligation whatsoever to furnish any maintenance or support services with respect to Along.',
        ],
      },
      {
        heading: '3. Warranty & product claims',
        paragraphs: [
          'To the maximum extent permitted by applicable law, Along is provided "as is". In the event of any failure of Along to conform to any applicable warranty, you may notify Apple, and Apple will refund the purchase price (if any) for the app; Apple will have no other warranty obligation whatsoever.',
          'Licensor, not Apple, is responsible for addressing any claims by you or any third party relating to Along or your possession and use of Along, including product liability claims, regulatory conformity claims, consumer protection claims, and intellectual property infringement claims.',
        ],
      },
      {
        heading: '4. Legal compliance',
        paragraphs: [
          'You represent and warrant that you are not located in a country subject to a U.S. Government embargo or designated as a "terrorist supporting" country, and that you are not listed on any U.S. Government list of prohibited or restricted parties.',
        ],
      },
      {
        heading: '5. Third-party beneficiary (Apple)',
        paragraphs: [
          'You and Licensor acknowledge and agree that Apple, and Apple’s subsidiaries, are third-party beneficiaries of this EULA, and that upon your acceptance of the terms and conditions of this EULA, Apple will have the right (and will be deemed to have accepted the right) to enforce this EULA against you as a third-party beneficiary thereof.',
        ],
      },
      {
        heading: '6. Licensor contact',
        paragraphs: [
          'Direct any questions, complaints, or claims regarding Along to Proper Noun Studio at ' + SUPPORT_EMAIL + '.',
        ],
      },
    ],
  },

  support: {
    eyebrow: 'SUPPORT',
    title: 'Help with Along.',
    updated: LEGAL_EFFECTIVE_DATE,
    lead: 'Answers for tracking your protocol, managing your App Store membership, exporting backups, or deleting your account.',
    sections: [
      {
        heading: 'Contact support',
        paragraphs: [
          'Email us at ' + SUPPORT_EMAIL + ' with your iOS version and a brief description of what happened. Please do not include sensitive medical details or private health notes in support emails.',
        ],
      },
      {
        heading: 'Managing or restoring your membership',
        paragraphs: [
          'Memberships are billed and managed through Apple. To switch plans or cancel auto-renewal, open your iPhone Settings → Apple Account → Subscriptions → Along.',
          'If you reinstalled Along or switched iPhones, tap "Restore Purchases" on the Membership screen or in Settings while signed into the same Apple Account.',
        ],
      },
      {
        heading: 'Backups, export & account deletion',
        paragraphs: [
          'Export a full JSON copy of your protocol, logs, and Vault records anytime in Settings → Your data → Export backup.',
          'To delete a signed-in account and its cloud backup permanently, open Settings → Account → Delete account. Deleting your account does not automatically cancel an active Apple App Store subscription; cancel that in iOS Subscriptions.',
        ],
      },
      {
        heading: 'Protocol & Vault questions',
        paragraphs: [
          'All peptide names, amounts, schedules, and Vault entries come strictly from you. Logging a dose never deducts from a vial in Vault, and unlogged days are treated neutrally — never as failures or broken streaks.',
          'Along cannot answer clinical, symptom, or dosing questions. Please contact a licensed healthcare professional for medical guidance, or call local emergency services for urgent symptoms.',
        ],
      },
    ],
  },
};

export interface SiteConfig {
  readonly name: string;
  readonly businessName: string;
  readonly street: string;
  readonly number: string;
  readonly neighborhood: string;
  readonly city: string;
  readonly state: string;
  readonly zipCode: string;
  readonly whatsapp: string;
  readonly phoneDisplay: string;
  readonly instagram: string;
  readonly instagramUsername: string;
  readonly facebook: string;
  readonly email: string;
  readonly siteUrl: string;
  readonly timezone: string;
  readonly openingHours: {
    readonly weekdays: string;
    readonly saturday: string;
  };
  readonly googleMapsUrl: string;
  readonly mapEmbedUrl: string;
  readonly googleRating: number;
  readonly googleReviewCount: number;
  readonly defaultWhatsappMessage: string;
}

export const siteConfig: SiteConfig = {
  name: 'Alpha Tecnologia',
  businessName: 'Alpha Tecnologia',
  street: 'R. Cussy de Almeida Júnior',
  number: '2463',
  neighborhood: 'Higienópolis',
  city: 'Araçatuba',
  state: 'SP',
  zipCode: '16025-255',
  whatsapp: '5518998127012',
  phoneDisplay: '(18) 99812-7012',
  instagram: 'https://www.instagram.com/ataalpha_tecnologia/',
  instagramUsername: '@ataalpha_tecnologia',
  facebook: 'https://www.facebook.com/profile.php?id=61560167499096',
  email: 'alphatecnologiaata@gmail.com',
  siteUrl: '',
  timezone: 'America/Sao_Paulo',
  openingHours: {
    weekdays: '09:00 - 18:00',
    saturday: '09:00 - 14:00',
  },
  googleMapsUrl: 'https://share.google/I2GE7fDjjYW5Z9apd',
  mapEmbedUrl: '',
  googleRating: 5.0,
  googleReviewCount: 52,
  defaultWhatsappMessage:
    'Olá! Vim pelo site da Alpha Tecnologia e gostaria de informações sobre um serviço.',
};

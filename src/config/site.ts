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
  mapEmbedUrl: 'https://www.google.com/maps/embed?pb=!1m18!1m12!1m3!1d3719.460797729359!2d-50.460521411145024!3d-21.213568499999994!2m3!1f0!2f0!3f0!3m2!1i1024!2i768!4f13.1!3m3!1m2!1s0x949643e1b2728da3%3A0xd4404c685174dc5!2sAlpha%20tecnologia!5e0!3m2!1spt-BR!2sbr!4v1797163427526!5m2!1spt-BR!2sbr',
  defaultWhatsappMessage:
    'Olá! Vim pelo site da Alpha Tecnologia e gostaria de informações sobre um serviço.',
};

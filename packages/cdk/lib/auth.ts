import * as cdk from 'aws-cdk-lib';
import * as cognito from 'aws-cdk-lib/aws-cognito';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import { SecretValue } from 'aws-cdk-lib';
import { Construct } from 'constructs';

/** Apple Developer: Services ID, Team ID, Key ID, and contents of the Sign in with Apple .p8 key. */
export interface AppleSignInConfig {
  readonly servicesId: string;
  readonly teamId: string;
  readonly keyId: string;
  /** PEM text of the private key (use \\n in env for newlines). */
  readonly privateKeyPem: string;
}

/** Auth emails (codes, password resets) sent through SES from a verified domain. */
export interface AuthEmailConfig {
  /** Verified SES domain, e.g. `rookjournal.com`. */
  readonly domain: string;
  /** Sender address on that domain, e.g. `no-reply@rookjournal.com`. */
  readonly fromEmail: string;
  readonly fromName: string;
  /** Cognito CustomMessage trigger that writes the branded subject and HTML for each flow. */
  readonly customMessageLambda: lambda.Function;
}

export interface AuthConstructProps {
  readonly postConfirmLambda: lambda.Function;
  /** Branded emails through SES. Without it, Cognito sends its default emails. */
  readonly email?: AuthEmailConfig;
  /** If set, registers Sign in with Apple as a federated IdP on the user pool. */
  readonly appleSignIn?: AppleSignInConfig;
}

/**
 * Cognito user pool + app client with SRP + OAuth (Hosted UI / Amplify signInWithRedirect).
 * Managed Cognito domain is created for OAuth; optional custom domain remains manual (see README).
 */
export class AuthConstruct extends Construct {
  public readonly userPool: cognito.UserPool;
  public readonly userPoolClient: cognito.UserPoolClient;
  /** Hosted UI hostname only, e.g. `repwise123456789012.auth.us-east-1.amazoncognito.com` (no scheme). */
  public readonly cognitoOAuthDomain: cognito.UserPoolDomain;

  constructor(scope: Construct, id: string, props: AuthConstructProps) {
    super(scope, id);

    const { postConfirmLambda, appleSignIn, email } = props;

    this.userPool = new cognito.UserPool(this, 'UserPool', {
      // Stateful: the pool name can't change without replacing the pool (and every user).
      userPoolName: 'repwise-user-pool',
      selfSignUpEnabled: true,
      signInAliases: { email: true },
      autoVerify: { email: true },
      passwordPolicy: {
        minLength: 8,
        requireLowercase: true,
        requireUppercase: true,
        requireDigits: true,
        requireSymbols: false,
      },
      lambdaTriggers: {
        postConfirmation: postConfirmLambda,
        ...(email ? { customMessage: email.customMessageLambda } : {}),
      },
      ...(email
        ? {
            email: cognito.UserPoolEmail.withSES({
              sesRegion: cdk.Stack.of(this).region,
              sesVerifiedDomain: email.domain,
              fromEmail: email.fromEmail,
              fromName: email.fromName,
            }),
          }
        : {}),
    });

    const account = cdk.Stack.of(this).account;
    // Kept as `repwise…`: a pool can hold only one Cognito-prefix domain, so CloudFormation's
    // create-before-delete replacement fails. Unused by the Rook app (it signs in with SRP).
    const domainPrefix = `repwise${account}`;
    this.cognitoOAuthDomain = this.userPool.addDomain('HostedUIDomain', {
      cognitoDomain: {
        domainPrefix,
      },
    });

    let appleProvider: cognito.UserPoolIdentityProviderApple | undefined;
    if (appleSignIn) {
      appleProvider = new cognito.UserPoolIdentityProviderApple(this, 'Apple', {
        clientId: appleSignIn.servicesId,
        teamId: appleSignIn.teamId,
        keyId: appleSignIn.keyId,
        privateKeyValue: SecretValue.unsafePlainText(appleSignIn.privateKeyPem),
        userPool: this.userPool,
        scopes: ['email', 'name'],
      });
    }

    const supportedIdentityProviders: cognito.UserPoolClientIdentityProvider[] = [
      cognito.UserPoolClientIdentityProvider.COGNITO,
    ];
    if (appleProvider) {
      supportedIdentityProviders.push(cognito.UserPoolClientIdentityProvider.APPLE);
    }

    this.userPoolClient = new cognito.UserPoolClient(this, 'UserPoolClient', {
      userPool: this.userPool,
      authFlows: { userSrp: true },
      generateSecret: false,
      oAuth: {
        flows: { authorizationCodeGrant: true },
        scopes: [
          cognito.OAuthScope.OPENID,
          cognito.OAuthScope.EMAIL,
          cognito.OAuthScope.PROFILE,
        ],
        callbackUrls: ['http://localhost:5173/', 'https://rookjournal.com/'],
        logoutUrls: ['http://localhost:5173/', 'https://rookjournal.com/'],
      },
      supportedIdentityProviders,
    });

    this.userPoolClient.node.addDependency(this.cognitoOAuthDomain);
    if (appleProvider) {
      this.userPoolClient.node.addDependency(appleProvider);
    }

    new cognito.CfnUserPoolGroup(this, 'BuilderAdminGroup', {
      userPoolId: this.userPool.userPoolId,
      groupName: 'builder-admin',
      description: 'Admin access to Rook workout builder AI configuration',
      precedence: 1,
    });
  }
}
